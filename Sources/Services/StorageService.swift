import Foundation
import SQLite3

/// SQLITE_TRANSIENT constant for safe string binding
private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// 数据持久化服务 - 使用原生 SQLite3 C API
final class StorageService {
    static let shared = StorageService()

    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.mypaste.history.db", qos: .userInitiated)

    private init() {
        openDatabase()
        createTable()
        migrateSchema()
    }

    deinit {
        sqlite3_close(db)
    }

    // MARK: - User Settings Helpers

    /// Read max history count from UserDefaults (synced with SettingsView @AppStorage)
    private var maxHistoryCount: Int {
        let val = UserDefaults.standard.integer(forKey: "maxHistoryCount")
        return val > 0 ? val : AppConstants.maxHistoryCount
    }

    // MARK: - Database Setup

    private func openDatabase() {
        let path = AppConstants.databasePath
        if sqlite3_open(path, &db) != SQLITE_OK {
            let errMsg = String(cString: sqlite3_errmsg(db))
            print("[StorageService] Failed to open database at \(path): \(errMsg)")
            // Attempt in-memory fallback so app doesn't crash
            sqlite3_open(":memory:", &db)
        }
        execute("PRAGMA journal_mode=WAL")
    }

    private func createTable() {
        let sql = """
            CREATE TABLE IF NOT EXISTS clipboard_items (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                content TEXT NOT NULL,
                contentType TEXT NOT NULL DEFAULT 'text',
                appName TEXT,
                isFavorite INTEGER NOT NULL DEFAULT 0,
                createdAt REAL NOT NULL,
                lastUsedAt REAL NOT NULL,
                useCount INTEGER NOT NULL DEFAULT 0
            );
            CREATE INDEX IF NOT EXISTS idx_clipboard_items_lastUsedAt ON clipboard_items(lastUsedAt);
            CREATE INDEX IF NOT EXISTS idx_clipboard_items_content ON clipboard_items(content);
            """
        if !execute(sql) {
            print("[StorageService] WARNING: Failed to create table, database may not function correctly")
        }
    }

    /// 数据库迁移：为已有表添加新列
    private func migrateSchema() {
        // Add ocr_text column if not exists
        // SQLite ALTER TABLE ADD COLUMN is safe — it's a no-op if column already exists (error is ignored)
        execute("ALTER TABLE clipboard_items ADD COLUMN ocrText TEXT")
    }

    // MARK: - Helpers

    @discardableResult
    private func execute(_ sql: String) -> Bool {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let err = errMsg.map { String(cString: $0) } ?? "unknown"
            print("[StorageService] SQL error: \(err)")
            sqlite3_free(errMsg)
            return false
        }
        return true
    }

    private func dateToDouble(_ date: Date) -> Double {
        date.timeIntervalSince1970
    }

    private func doubleToDate(_ val: Double) -> Date {
        Date(timeIntervalSince1970: val)
    }

    /// Safely bind a Swift String to a sqlite3 prepared statement parameter
    private func bindText(_ stmt: OpaquePointer?, index: Int32, value: String) {
        _ = value.withCString { cStr in
            sqlite3_bind_text(stmt, index, cStr, -1, SQLITE_TRANSIENT)
        }
    }

    private func readItem(from stmt: OpaquePointer?) -> ClipboardItem {
        let id = sqlite3_column_int64(stmt, 0)
        let content = String(cString: sqlite3_column_text(stmt, 1))
        let contentTypeRaw = String(cString: sqlite3_column_text(stmt, 2))
        let contentType = ClipboardContentType(rawValue: contentTypeRaw) ?? .text
        let appName: String? = sqlite3_column_type(stmt, 3) != SQLITE_NULL
            ? String(cString: sqlite3_column_text(stmt, 3)) : nil
        let isFavorite = sqlite3_column_int(stmt, 4) != 0
        let createdAt = doubleToDate(sqlite3_column_double(stmt, 5))
        let lastUsedAt = doubleToDate(sqlite3_column_double(stmt, 6))
        let useCount = Int(sqlite3_column_int(stmt, 7))
        let ocrText: String? = sqlite3_column_type(stmt, 8) != SQLITE_NULL
            ? String(cString: sqlite3_column_text(stmt, 8)) : nil

        return ClipboardItem(
            id: id,
            content: content,
            contentType: contentType,
            appName: appName,
            ocrText: ocrText,
            isFavorite: isFavorite,
            createdAt: createdAt,
            lastUsedAt: lastUsedAt,
            useCount: useCount
        )
    }

    // MARK: - CRUD Operations

    /// 保存新的剪切板条目
    @discardableResult
    func save(_ item: ClipboardItem) -> ClipboardItem {
        let sql = """
            INSERT INTO clipboard_items (content, contentType, appName, ocrText, isFavorite, createdAt, lastUsedAt, useCount)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            print("[StorageService] Failed to prepare insert statement")
            return item
        }
        defer { sqlite3_finalize(stmt) }

        bindText(stmt, index: 1, value: item.content)
        bindText(stmt, index: 2, value: item.contentType.rawValue)
        if let appName = item.appName {
            bindText(stmt, index: 3, value: appName)
        } else {
            sqlite3_bind_null(stmt, 3)
        }
        if let ocrText = item.ocrText {
            bindText(stmt, index: 4, value: ocrText)
        } else {
            sqlite3_bind_null(stmt, 4)
        }
        sqlite3_bind_int(stmt, 5, item.isFavorite ? 1 : 0)
        sqlite3_bind_double(stmt, 6, dateToDouble(item.createdAt))
        sqlite3_bind_double(stmt, 7, dateToDouble(item.lastUsedAt))
        sqlite3_bind_int(stmt, 8, Int32(item.useCount))

        if sqlite3_step(stmt) == SQLITE_DONE {
            var saved = item
            saved.id = sqlite3_last_insert_rowid(db)
            return saved
        }
        return item
    }

    /// 查询是否已存在相同内容（去重检查）
    func exists(content: String) -> ClipboardItem? {
        let sql = "SELECT * FROM clipboard_items WHERE content = ? ORDER BY createdAt DESC LIMIT 1"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }

        bindText(stmt, index: 1, value: content)

        if sqlite3_step(stmt) == SQLITE_ROW {
            return readItem(from: stmt)
        }
        return nil
    }

    /// 保存或更新（如果已存在相同内容则更新时间和计数）
    @discardableResult
    func saveOrUpdate(_ item: ClipboardItem) -> ClipboardItem {
        if let existing = exists(content: item.content) {
            let sql = """
                UPDATE clipboard_items SET lastUsedAt = ?, useCount = ?, appName = COALESCE(?, appName)
                WHERE id = ?
                """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return item }
            defer { sqlite3_finalize(stmt) }

            sqlite3_bind_double(stmt, 1, dateToDouble(Date()))
            sqlite3_bind_int(stmt, 2, Int32(existing.useCount + 1))
            if let appName = item.appName {
                bindText(stmt, index: 3, value: appName)
            } else {
                sqlite3_bind_null(stmt, 3)
            }
            sqlite3_bind_int64(stmt, 4, existing.id ?? 0)
            sqlite3_step(stmt)

            var updated = existing
            updated.lastUsedAt = Date()
            updated.useCount += 1
            return updated
        } else {
            return save(item)
        }
    }

    /// 获取所有历史记录（按时间倒序），使用用户设置的最大条数
    /// 收藏条目始终返回，不受 LIMIT 限制
    func fetchAll(limit: Int? = nil) -> [ClipboardItem] {
        let effectiveLimit = limit ?? maxHistoryCount
        // Union: all favorites (unlimited) + most recent non-favorites (limited),
        // then sort the combined result by lastUsedAt descending.
        let sql = """
            SELECT * FROM (
                SELECT * FROM clipboard_items WHERE isFavorite = 1
                UNION ALL
                SELECT * FROM (
                    SELECT * FROM clipboard_items WHERE isFavorite = 0
                    ORDER BY lastUsedAt DESC LIMIT ?
                )
            )
            ORDER BY lastUsedAt DESC
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int(stmt, 1, Int32(effectiveLimit))

        var items: [ClipboardItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            items.append(readItem(from: stmt))
        }
        return items
    }

    /// 搜索历史记录（同时搜索内容和应用名称，转义 LIKE 通配符）
    func search(query: String, limit: Int = 50) -> [ClipboardItem] {
        // Escape LIKE wildcards in user input
        let escaped = query
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")

        let sql = """
            SELECT * FROM clipboard_items
            WHERE content LIKE ? ESCAPE '\\'
               OR appName LIKE ? ESCAPE '\\'
               OR ocrText LIKE ? ESCAPE '\\'
            ORDER BY lastUsedAt DESC LIMIT ?
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        let pattern = "%\(escaped)%"
        bindText(stmt, index: 1, value: pattern)
        bindText(stmt, index: 2, value: pattern)
        bindText(stmt, index: 3, value: pattern)
        sqlite3_bind_int(stmt, 4, Int32(limit))

        var items: [ClipboardItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            items.append(readItem(from: stmt))
        }
        return items
    }

    /// 更新图片条目的 OCR 识别文本
    func updateOCRText(id: Int64, ocrText: String) {
        let sql = "UPDATE clipboard_items SET ocrText = ? WHERE id = ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        bindText(stmt, index: 1, value: ocrText)
        sqlite3_bind_int64(stmt, 2, id)
        sqlite3_step(stmt)
    }

    /// 更新条目的使用时间和次数（选中使用时调用，使其排到最前）
    func touchItem(_ item: ClipboardItem) {
        guard let id = item.id else { return }
        let sql = "UPDATE clipboard_items SET lastUsedAt = ?, useCount = useCount + 1 WHERE id = ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_double(stmt, 1, dateToDouble(Date()))
        sqlite3_bind_int64(stmt, 2, id)
        sqlite3_step(stmt)
    }

    /// 切换收藏状态
    func toggleFavorite(_ item: ClipboardItem) {
        guard let id = item.id else { return }
        let sql = "UPDATE clipboard_items SET isFavorite = NOT isFavorite WHERE id = ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int64(stmt, 1, id)
        sqlite3_step(stmt)
    }

    /// 删除单条记录，返回被删除的条目（用于清理图片文件）
    @discardableResult
    func delete(_ item: ClipboardItem) -> ClipboardItem? {
        guard let id = item.id else { return nil }

        // Clean up image file if applicable
        if item.contentType == .image {
            cleanupImageFile(path: item.content)
        }

        let sql = "DELETE FROM clipboard_items WHERE id = ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int64(stmt, 1, id)
        sqlite3_step(stmt)
        return item
    }

    /// 清空所有历史（可选保留收藏），同时清理图片文件
    func clearAll(keepFavorites: Bool = true) {
        // First collect image items to clean up
        let imageItems: [ClipboardItem]
        if keepFavorites {
            imageItems = fetchImageItems(favoritesOnly: false, excludeFavorites: true)
        } else {
            imageItems = fetchImageItems(favoritesOnly: false, excludeFavorites: false)
        }

        // Delete from database
        if keepFavorites {
            execute("DELETE FROM clipboard_items WHERE isFavorite = 0")
        } else {
            execute("DELETE FROM clipboard_items")
        }

        // Clean up image files
        for item in imageItems {
            cleanupImageFile(path: item.content)
        }
    }

    /// 清理超出最大条数的旧记录（保留收藏），同时清理图片文件
    func pruneOldItems(maxCount: Int? = nil) {
        let effectiveMax = maxCount ?? maxHistoryCount

        // First get items that will be pruned (for image cleanup)
        let prunedImages = fetchPrunedImageItems(maxCount: effectiveMax)

        let sql = """
            DELETE FROM clipboard_items
            WHERE isFavorite = 0
            AND id NOT IN (
                SELECT id FROM clipboard_items
                WHERE isFavorite = 0
                ORDER BY lastUsedAt DESC
                LIMIT ?
            )
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int(stmt, 1, Int32(effectiveMax))
        sqlite3_step(stmt)

        // Clean up image files
        for item in prunedImages {
            cleanupImageFile(path: item.content)
        }
    }

    // MARK: - Image Cleanup Helpers

    private func cleanupImageFile(path: String) {
        guard !path.isEmpty else { return }
        try? FileManager.default.removeItem(atPath: path)
    }

    private func fetchImageItems(favoritesOnly: Bool, excludeFavorites: Bool) -> [ClipboardItem] {
        var sql = "SELECT * FROM clipboard_items WHERE contentType = 'image'"
        if favoritesOnly {
            sql += " AND isFavorite = 1"
        } else if excludeFavorites {
            sql += " AND isFavorite = 0"
        }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        var items: [ClipboardItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            items.append(readItem(from: stmt))
        }
        return items
    }

    private func fetchPrunedImageItems(maxCount: Int) -> [ClipboardItem] {
        let sql = """
            SELECT * FROM clipboard_items
            WHERE isFavorite = 0 AND contentType = 'image'
            AND id NOT IN (
                SELECT id FROM clipboard_items
                WHERE isFavorite = 0
                ORDER BY lastUsedAt DESC
                LIMIT ?
            )
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int(stmt, 1, Int32(maxCount))

        var items: [ClipboardItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            items.append(readItem(from: stmt))
        }
        return items
    }
}
