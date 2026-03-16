import Foundation

/// 剪切板内容类型
enum ClipboardContentType: String, Codable {
    case text
    case richText
    case image
    case url
    case filePath
}

/// 剪切板历史记录条目
struct ClipboardItem: Identifiable, Equatable {
    var id: Int64?
    var content: String
    var contentType: ClipboardContentType
    var appName: String?
    var ocrText: String?
    var isFavorite: Bool
    var createdAt: Date
    var lastUsedAt: Date
    var useCount: Int

    /// Maximum content length to store (prevent DB bloat from huge pastes)
    static let maxContentLength = 50_000

    /// Shared formatter to avoid repeated allocation
    private static let relativeDateFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()

    init(
        id: Int64? = nil,
        content: String,
        contentType: ClipboardContentType = .text,
        appName: String? = nil,
        ocrText: String? = nil,
        isFavorite: Bool = false,
        createdAt: Date = Date(),
        lastUsedAt: Date = Date(),
        useCount: Int = 0
    ) {
        self.id = id
        // Truncate extremely long content to prevent DB bloat
        if contentType != .image && content.count > Self.maxContentLength {
            self.content = String(content.prefix(Self.maxContentLength))
        } else {
            self.content = content
        }
        self.contentType = contentType
        self.appName = appName
        self.ocrText = ocrText
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
        self.useCount = useCount
    }

    /// Content preview (truncated for display)
    var preview: String {
        if contentType == .image {
            if let ocr = ocrText, !ocr.isEmpty {
                let trimmed = ocr.replacingOccurrences(of: "\n", with: " ").prefix(60)
                return "[Image: \(trimmed)]"
            }
            return "[Image]"
        }
        let maxLength = 100
        if content.count > maxLength {
            return String(content.prefix(maxLength)) + "..."
        }
        return content
    }

    /// Relative time display (uses system locale)
    var timeAgo: String {
        Self.relativeDateFormatter.localizedString(for: createdAt, relativeTo: Date())
    }
}
