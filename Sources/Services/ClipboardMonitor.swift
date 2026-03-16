import AppKit
import Foundation

/// 剪切板监控服务 - 通过轮询检测剪切板变化
final class ClipboardMonitor: ObservableObject {
    static let shared = ClipboardMonitor()

    @Published var items: [ClipboardItem] = []

    private var timer: Timer?
    private var lastChangeCount: Int = 0
    private let pasteboard = NSPasteboard.general
    private let storage = StorageService.shared

    /// 剪切板变化回调
    var onClipboardChange: ((ClipboardItem) -> Void)?

    /// Read polling interval from UserDefaults (synced with SettingsView @AppStorage)
    private var pollingInterval: TimeInterval {
        let val = UserDefaults.standard.double(forKey: "pollingInterval")
        return val > 0 ? val : AppConstants.pollingInterval
    }

    private init() {
        lastChangeCount = pasteboard.changeCount
        loadHistory()
    }

    /// 开始监控
    func start() {
        guard timer == nil else { return }
        // Use block-based timer with [weak self] to avoid retain cycle
        let t = Timer(timeInterval: pollingInterval, repeats: true) { [weak self] _ in
            self?.checkClipboard()
        }
        RunLoop.current.add(t, forMode: .common)
        timer = t
    }

    /// 停止监控
    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Restart timer (e.g. after polling interval changes)
    func restart() {
        stop()
        start()
    }

    /// 从数据库加载历史记录
    func loadHistory() {
        items = storage.fetchAll()
    }

    /// 检查剪切板变化
    private func checkClipboard() {
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        if shouldExclude() { return }

        let appName = NSWorkspace.shared.frontmostApplication?.localizedName

        if let item = readClipboardContent(appName: appName) {
            saveItem(item)
        }
    }

    /// 检查是否应该排除当前剪切板内容
    private func shouldExclude() -> Bool {
        let types = pasteboard.types ?? []
        for type in types {
            if AppConstants.concealedTypes.contains(type.rawValue) {
                return true
            }
        }

        if let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier {
            if AppConstants.excludedBundleIDs.contains(bundleID) {
                return true
            }
        }

        return false
    }

    /// 图片文件扩展名
    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "bmp", "tiff", "tif", "webp", "heic"]

    /// 读取剪切板内容
    private func readClipboardContent(appName: String?) -> ClipboardItem? {
        // Priority: image > URL > file path > plain text
        // Image first, so screenshots and copied images are always saved as image type

        // 1. Image data (screenshots, copy from image editors, etc.)
        if let imageData = pasteboard.data(forType: .tiff) ?? pasteboard.data(forType: .png) {
            if let savedPath = saveImage(imageData) {
                return ClipboardItem(
                    content: savedPath,
                    contentType: .image,
                    appName: appName
                )
            }
        }

        // 2. File URL — if it's an image file, treat as image; otherwise as filePath
        if let fileURLString = pasteboard.propertyList(forType: .fileURL) as? String,
           !fileURLString.isEmpty,
           let fileURL = URL(string: fileURLString)
        {
            let ext = fileURL.pathExtension.lowercased()
            if Self.imageExtensions.contains(ext),
               let imageData = try? Data(contentsOf: fileURL),
               let savedPath = saveImage(imageData)
            {
                return ClipboardItem(
                    content: savedPath,
                    contentType: .image,
                    appName: appName
                )
            }
            return ClipboardItem(
                content: fileURLString,
                contentType: .filePath,
                appName: appName
            )
        }

        // 3. URL
        if let urlString = pasteboard.string(forType: .URL),
           !urlString.isEmpty
        {
            return ClipboardItem(
                content: urlString,
                contentType: .url,
                appName: appName
            )
        }

        // 4. Plain text
        if let text = pasteboard.string(forType: .string),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            let contentType: ClipboardContentType
            if let url = URL(string: text), url.scheme != nil, url.host != nil {
                contentType = .url
            } else {
                contentType = .text
            }
            return ClipboardItem(
                content: text,
                contentType: contentType,
                appName: appName
            )
        }

        return nil
    }

    /// 保存图片到本地文件
    private func saveImage(_ data: Data) -> String? {
        let fileName = UUID().uuidString + ".png"
        let filePath = AppConstants.imageStorageDirectory.appendingPathComponent(fileName)

        guard let image = NSImage(data: data),
              let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:])
        else {
            return nil
        }

        do {
            try pngData.write(to: filePath)
            return filePath.path
        } catch {
            print("[ClipboardMonitor] Failed to save image: \(error)")
            return nil
        }
    }

    /// 保存条目到数据库并更新列表
    private func saveItem(_ item: ClipboardItem) {
        let savedItem = storage.saveOrUpdate(item)
        storage.pruneOldItems()
        loadHistory()
        onClipboardChange?(savedItem)

        // 异步 OCR 识别图片中的文字
        if savedItem.contentType == .image, let id = savedItem.id {
            OCRService.shared.recognizeText(imageAt: savedItem.content) { [weak self] ocrText in
                guard let ocrText = ocrText else { return }
                // DB 操作和 UI 刷新都在主线程，避免多线程写入 SQLite
                DispatchQueue.main.async {
                    self?.storage.updateOCRText(id: id, ocrText: ocrText)
                    self?.loadHistory()
                }
            }
        }
    }

    /// 将某条记录复制回剪切板，并更新使用时间使其排到最前
    func copyToClipboard(_ item: ClipboardItem) {
        pasteboard.clearContents()

        switch item.contentType {
        case .image:
            if let image = NSImage(contentsOfFile: item.content) {
                pasteboard.writeObjects([image])
            }
        case .url:
            pasteboard.setString(item.content, forType: .string)
        default:
            pasteboard.setString(item.content, forType: .string)
        }

        lastChangeCount = pasteboard.changeCount

        // Update lastUsedAt so this item sorts to the top next time
        storage.touchItem(item)
    }

    /// 删除条目
    func deleteItem(_ item: ClipboardItem) {
        storage.delete(item)
        loadHistory()
    }

    /// 切换收藏
    func toggleFavorite(_ item: ClipboardItem) {
        storage.toggleFavorite(item)
        loadHistory()
    }

    /// 清空历史
    func clearAll(keepFavorites: Bool = true) {
        storage.clearAll(keepFavorites: keepFavorites)
        loadHistory()
    }

    /// 搜索
    func search(query: String) {
        if query.isEmpty {
            loadHistory()
            return
        }
        items = storage.search(query: query)
    }
}
