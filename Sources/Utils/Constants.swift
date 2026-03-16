import Foundation

enum AppConstants {
    static let appName = "Posta"

    // Clipboard monitoring
    static let pollingInterval: TimeInterval = 0.5

    // Storage
    static let maxHistoryCount = 200
    static let databaseFileName = "clipboard_history.sqlite"

    // UI
    static let panelWidth: CGFloat = 380
    static let panelHeight: CGFloat = 420
    static let pageSize = 9

    // Excluded password manager bundle IDs
    static let excludedBundleIDs: Set<String> = [
        "com.agilebits.onepassword7",
        "com.1password.1password",
        "com.bitwarden.desktop",
        "com.lastpass.LastPass",
        "com.dashlane.Dashlane",
        "org.keepassxc.keepassxc",
        "com.keepersecurity.keeper",
    ]

    // Pasteboard types to exclude (password manager markers)
    static let concealedTypes: [String] = [
        "org.nspasteboard.ConcealedType",
        "org.nspasteboard.TransientType",
        "com.agilebits.onepassword",
    ]

    static var appSupportDirectory: URL {
        let fileManager = FileManager.default
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent(appName)
        try? fileManager.createDirectory(at: appDir, withIntermediateDirectories: true)
        return appDir
    }

    static var databasePath: String {
        appSupportDirectory.appendingPathComponent(databaseFileName).path
    }

    static var imageStorageDirectory: URL {
        let dir = appSupportDirectory.appendingPathComponent("images")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
