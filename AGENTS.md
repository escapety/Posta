# AGENTS.md - Posta

Posta is a native macOS menu-bar clipboard history manager built with Swift,
SwiftUI, and AppKit. It uses Swift Package Manager (SPM) with zero third-party
dependencies. Minimum deployment target is macOS 13.0 (Ventura).

## Build Commands

```bash
# Debug build (fast, for development)
swift build

# Release build (optimized)
swift build -c release

# Build .app bundle (compile + assemble + ad-hoc codesign)
bash scripts/build-app.sh

# Build distributable DMG
bash scripts/build-dmg.sh
```

## Testing

There are no tests in this project. No test target is defined in `Package.swift`
and no `Tests/` directory exists. If adding tests:

- Create a `Tests/PostaTests/` directory
- Add a `.testTarget(name: "PostaTests", dependencies: ["Posta"])` to `Package.swift`
  (note: the main target is an `executableTarget`, so test integration may require
  extracting a library target)
- Use XCTest framework
- Run with: `swift test`
- Run a single test: `swift test --filter PostaTests.SomeTestClass/testMethodName`

## Linting / Formatting

No linter (SwiftLint) or formatter (SwiftFormat) is configured. There are no
`.swiftlint.yml`, `.swiftformat`, or `.editorconfig` files. No Cursor rules or
Copilot instructions exist. Follow the conventions established in the codebase
as documented below.

## Project Structure

```
Sources/
  App/
    PostaApp.swift              # @main entry point, NSApplication bootstrap
    AppDelegate.swift           # Menu bar, floating panel, lifecycle, context menu
  Models/
    ClipboardItem.swift         # Core data model (struct, Identifiable, Equatable)
  Services/
    ClipboardMonitor.swift      # Clipboard polling, change detection, ObservableObject
    StorageService.swift        # SQLite3 CRUD via raw C API, schema migration
    HotKeyService.swift         # Global hotkey via Carbon API
    PasteService.swift          # Simulates Cmd+V via CGEvent
    OCRService.swift            # Vision framework OCR for images
  Views/
    ClipboardHistoryView.swift  # Main history panel (search, pagination, keyboard nav)
    ClipboardItemRow.swift      # Individual clipboard item row
    SettingsView.swift          # Preferences form
  Utils/
    Constants.swift             # App-wide constants (paths, defaults, excluded IDs)
Resources/
  Info.plist                    # Bundle metadata (LSUIElement: true, bundle ID)
  AppIcon.icns                  # App icon
scripts/
  build-app.sh                  # Builds release binary, assembles .app, codesigns
  build-dmg.sh                  # Creates distributable DMG
```

## Architecture

- **Service-oriented with singletons**: All services use `static let shared`
  singleton pattern (`StorageService.shared`, `ClipboardMonitor.shared`, etc.).
- **Reactive UI**: `ClipboardMonitor` is an `ObservableObject` with `@Published`
  properties. Views observe it via `@ObservedObject`.
- **User preferences**: Stored via `@AppStorage` (backed by `UserDefaults`).
  Services read from `UserDefaults` directly for runtime values.
- **No Dock icon**: The app runs as `LSUIElement` with `.accessory` activation
  policy. A non-activating `NSPanel` (floating panel) keeps focus on the
  previously active app.
- **System frameworks only**: SQLite3 (C API), Carbon (hotkeys), CoreGraphics
  (event simulation), Vision (OCR). No Swift packages or CocoaPods.

## Code Style Guidelines

### Imports

- Import only what is needed. Prefer specific framework imports over `import Foundation`
  when a more specific framework is required.
- Order: system frameworks first (`AppKit`, `Foundation`, `SwiftUI`, etc.).
  No third-party imports exist.

### Naming

- **Types**: `UpperCamelCase` for structs, classes, enums, protocols
  (`ClipboardItem`, `StorageService`, `HotKeyModifier`).
- **Properties/methods**: `lowerCamelCase` (`maxHistoryCount`, `loadHistory()`).
- **Constants**: Static properties on caseless enums (`AppConstants.pageSize`).
- **Singletons**: Always named `shared` (`StorageService.shared`).
- **Private helpers**: prefixed with context when useful (e.g., `bindText`,
  `readItem`, `cleanupImageFile`).

### Types and Data Modeling

- Models are **structs** conforming to `Identifiable` and `Equatable`.
- Enums use `String` raw values when persisted (`ClipboardContentType`).
- Use caseless enums for namespace-only constants (`enum AppConstants`).
- Optional properties use `?` — never force-unwrap stored properties.

### Formatting

- 4-space indentation.
- Opening braces on same line.
- Trailing commas in multi-line collections and enum cases.
- Use `// MARK: -` section headers to organize code within files
  (e.g., `// MARK: - Database Setup`, `// MARK: - CRUD Operations`).
- Multi-line string literals use `"""` triple quotes for SQL.
- Use `guard` for early returns, especially in SQLite prepare/step patterns.

### Error Handling

- **No throwing functions** in services. Errors are handled inline:
  - SQLite failures: log with `print("[ServiceName] ...")` and return
    a safe default (empty array, original item, nil).
  - File operations: use `try?` to silently ignore failures (e.g., image cleanup).
  - Database open failure: fall back to in-memory database.
- Logging uses `print("[ClassName] message")` with bracketed class prefix.

### Documentation

- Doc comments (`///`) on types, public/internal methods, and key properties.
- Some comments are in Chinese (the original developer's language) — this is fine,
  preserve them when editing existing code.
- Use `/// - Parameters:` format for documenting function parameters when there
  are multiple (see `OCRService.recognizeText`).

### SwiftUI Views

- Views are structs. Subviews are extracted as computed properties
  (e.g., `private var searchBar: some View`).
- Use `@ViewBuilder` for computed properties that switch on state.
- Callbacks from child views use closure properties (`onSelect`, `onDelete`).
- Avoid `@State` for data that should be shared — use `@ObservedObject` with
  the shared singleton monitor instead.

### Concurrency and Thread Safety

- `StorageService` has a serial `DispatchQueue` for DB safety (though most
  calls currently happen on main thread).
- `OCRService` processes on a background `.utility` queue, dispatches results
  back to `DispatchQueue.main`.
- Use `[weak self]` in closures (timers, async callbacks) to avoid retain cycles.
- Image loading (thumbnails) happens on `DispatchQueue.global(qos: .userInitiated)`.

### SQLite Patterns

- Always use prepared statements (`sqlite3_prepare_v2` / `sqlite3_finalize`).
- Use `defer { sqlite3_finalize(stmt) }` immediately after preparing.
- Bind text with the `bindText` helper (uses `SQLITE_TRANSIENT`).
- Use `@discardableResult` on write operations that return values.
- WAL journal mode is enabled for concurrent read performance.

### Access Control

- Services are `final class` with `private init()` (singleton enforcement).
- Use `private` for implementation details, internal methods, and stored
  properties. No `public` access — the app is a single module.
- Mark functions `@objc` only when required for selectors (AppDelegate actions).

### Key Patterns to Follow

- When adding a new service, follow the singleton pattern with `static let shared`
  and `private init()`.
- When adding new clipboard content types, update the `ClipboardContentType` enum,
  `readClipboardContent` in `ClipboardMonitor`, and `copyToClipboard`.
- When adding new user preferences, use `@AppStorage` in the view and read from
  `UserDefaults` in services (see `pollingInterval` / `maxHistoryCount` pattern).
- Database schema changes go in `migrateSchema()` using `ALTER TABLE ADD COLUMN`
  (SQLite ignores duplicates).
