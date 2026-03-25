import SwiftUI

/// 剪切板历史主视图 - 每页固定 9 条，Tab 翻页
struct ClipboardHistoryView: View {
    @ObservedObject var monitor = ClipboardMonitor.shared
    @State private var searchText = ""
    @State private var selectedIndex: Int = 0
    @State private var currentPage: Int = 0
    @State private var showFavoritesOnly = false
    @State private var showClearConfirmation = false
    @State private var keyMonitor: Any?

    /// Custom notification posted by AppDelegate when the panel is shown
    static let panelDidOpenNotification = Notification.Name("PostaPanelDidOpen")

    private let panelDidOpen = NotificationCenter.default.publisher(
        for: ClipboardHistoryView.panelDidOpenNotification
    )

    /// Called with the selected item when user picks one
    var onItemSelected: ((ClipboardItem) -> Void)?
    var onDismiss: (() -> Void)?

    private let pageSize = AppConstants.pageSize

    /// All items after filtering
    private var allItems: [ClipboardItem] {
        if showFavoritesOnly {
            return monitor.items.filter { $0.isFavorite }
        }
        return monitor.items
    }

    /// Total page count
    private var totalPages: Int {
        max(1, (allItems.count + pageSize - 1) / pageSize)
    }

    /// Items on the current page (up to 9)
    private var pageItems: [ClipboardItem] {
        let start = currentPage * pageSize
        guard start < allItems.count else { return [] }
        let end = min(start + pageSize, allItems.count)
        return Array(allItems[start..<end])
    }

    private var shortcutDisplayText: String {
        HotKeyService.shared.currentModifier.displayName
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            filterBar
            Divider()

            if allItems.isEmpty {
                emptyView
            } else {
                itemList
            }

            Divider()
            bottomBar
        }
        .frame(width: AppConstants.panelWidth, height: AppConstants.panelHeight)
        .background(VisualEffectView(material: .popover, blendingMode: .behindWindow))
        .cornerRadius(10)
        .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 5)
        .onAppear {
            selectedIndex = 0
            currentPage = 0
            searchText = ""
            showFavoritesOnly = false
            installKeyMonitor()
        }
        .onDisappear {
            removeKeyMonitor()
        }
        .onReceive(panelDidOpen) { _ in
            // Reset to first page every time the panel opens
            selectedIndex = 0
            currentPage = 0
            if !searchText.isEmpty {
                searchText = ""
            }
        }
        .alert("Clear History", isPresented: $showClearConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Clear", role: .destructive) {
                monitor.clearAll(keepFavorites: true)
            }
        } message: {
            Text("This will remove all clipboard history except favorites. This action cannot be undone.")
        }
    }

    // MARK: - Keyboard

    private static let numberKeyCodes: [Int: Int] = [
        18: 1, 19: 2, 20: 3, 21: 4, 23: 5,
        22: 6, 26: 7, 28: 8, 25: 9,
    ]

    /// Check if the current first responder has active IME composing text
    private func isIMEComposing() -> Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        if let textInput = responder as? NSTextInputClient {
            let range = textInput.markedRange()
            return range.location != NSNotFound && range.length > 0
        }
        return false
    }

    private func installKeyMonitor() {
        // Prevent duplicate monitors
        removeKeyMonitor()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // When IME is composing, let all keys pass through to the IME
            if isIMEComposing() {
                return event
            }

            let keyCode = Int(event.keyCode)

            switch keyCode {
            case 126: // Up
                moveSelection(-1)
                return nil
            case 125: // Down
                moveSelection(1)
                return nil
            case 36: // Return
                confirmSelection()
                return nil
            case 48: // Tab
                if event.modifierFlags.contains(.shift) {
                    prevPage()
                } else {
                    nextPage()
                }
                return nil
            case 122: // F1 → Show All
                showFavoritesOnly = false
                currentPage = 0
                selectedIndex = 0
                return nil
            case 120: // F2 → Show Favorites
                showFavoritesOnly = true
                currentPage = 0
                selectedIndex = 0
                return nil
            default:
                if let num = Self.numberKeyCodes[keyCode],
                   event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty
                {
                    quickSelect(num)
                    return nil
                }
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
    }

    private func moveSelection(_ delta: Int) {
        let newIndex = selectedIndex + delta
        if newIndex < 0 {
            if currentPage > 0 {
                currentPage -= 1
                selectedIndex = pageItems.count - 1
            }
        } else if newIndex >= pageItems.count {
            if currentPage < totalPages - 1 {
                currentPage += 1
                selectedIndex = 0
            }
        } else {
            selectedIndex = newIndex
        }
    }

    private func confirmSelection() {
        if !pageItems.isEmpty, selectedIndex < pageItems.count {
            selectItem(pageItems[selectedIndex])
        }
    }

    private func quickSelect(_ number: Int) {
        let index = number - 1
        if index < pageItems.count {
            selectItem(pageItems[index])
        }
    }

    private func nextPage() {
        if currentPage < totalPages - 1 {
            currentPage += 1
            selectedIndex = 0
        } else {
            currentPage = 0
            selectedIndex = 0
        }
    }

    private func prevPage() {
        if currentPage > 0 {
            currentPage -= 1
            selectedIndex = 0
        } else {
            currentPage = totalPages - 1
            selectedIndex = 0
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .font(.system(size: 13))

            TextField("Search...", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .onChange(of: searchText) { newValue in
                    monitor.search(query: newValue)
                    currentPage = 0
                    selectedIndex = 0
                }

            if !searchText.isEmpty {
                Button(action: {
                    searchText = ""
                    monitor.loadHistory()
                    currentPage = 0
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    // MARK: - Filter Bar

    private var filterBar: some View {
        HStack(spacing: 10) {
            filterButton(title: "All", isActive: !showFavoritesOnly) {
                showFavoritesOnly = false
                currentPage = 0
                selectedIndex = 0
            }
            filterButton(title: "Favorites", isActive: showFavoritesOnly) {
                showFavoritesOnly = true
                currentPage = 0
                selectedIndex = 0
            }
            Spacer()
            Text("\(allItems.count) items")
                .font(.system(size: 9))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }

    private func filterButton(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: isActive ? .semibold : .regular))
                .foregroundColor(isActive ? .accentColor : .secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(isActive ? Color.accentColor.opacity(0.1) : Color.clear)
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Item List

    private var itemList: some View {
        ScrollView(.vertical, showsIndicators: false) {
        VStack(spacing: 1) {
            ForEach(Array(pageItems.enumerated()), id: \.element.id) { index, item in
                ClipboardItemRow(
                    item: item,
                    displayNumber: index + 1,
                    isSelected: selectedIndex == index,
                    onSelect: { selectItem(item) },
                    onDelete: {
                        monitor.deleteItem(item)
                        let newTotal = allItems.count - 1
                        let newTotalPages = max(1, (newTotal + pageSize - 1) / pageSize)
                        if currentPage >= newTotalPages {
                            currentPage = max(0, newTotalPages - 1)
                        }
                        if selectedIndex >= pageItems.count - 1 {
                            selectedIndex = max(0, pageItems.count - 2)
                        }
                    },
                    onToggleFavorite: {
                        monitor.toggleFavorite(item)
                    }
                )
            }

            // Fill empty slots to keep layout stable
            let emptySlots = pageSize - pageItems.count
            if emptySlots > 0 {
                ForEach(0..<emptySlots, id: \.self) { _ in
                    Color.clear.frame(height: 28)
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        }
    }

    // MARK: - Empty State

    private var emptyView: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: showFavoritesOnly ? "star" : "clipboard")
                .font(.system(size: 28))
                .foregroundColor(.secondary.opacity(0.5))

            if showFavoritesOnly {
                Text("No favorites yet")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            } else if !searchText.isEmpty {
                Text("No results found")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            } else {
                Text("No clipboard history yet")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        HStack(spacing: 0) {
            Button(action: { showClearConfirmation = true }) {
                Image(systemName: "trash")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("Clear history")

            Spacer()

            if totalPages > 1 {
                HStack(spacing: 4) {
                    Text("Shift+Tab")
                        .font(.system(size: 8))
                        .foregroundColor(.secondary.opacity(0.5))

                    Button(action: prevPage) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9))
                            .foregroundColor(currentPage > 0 ? .secondary : .secondary.opacity(0.3))
                    }
                    .buttonStyle(.plain)

                    Text("\(currentPage + 1)/\(totalPages)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)

                    Button(action: nextPage) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9))
                            .foregroundColor(currentPage < totalPages - 1 ? .secondary : .secondary.opacity(0.3))
                    }
                    .buttonStyle(.plain)

                    Text("Tab")
                        .font(.system(size: 8))
                        .foregroundColor(.secondary.opacity(0.5))
                }
            }

            Spacer()

            Text("F1/F2")
                .font(.system(size: 8))
                .foregroundColor(.secondary.opacity(0.5))
                .help("F1: All, F2: Favorites")

            Text("·")
                .font(.system(size: 8))
                .foregroundColor(.secondary.opacity(0.3))
                .padding(.horizontal, 2)

            Text(shortcutDisplayText)
                .font(.system(size: 8))
                .foregroundColor(.secondary.opacity(0.5))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    // MARK: - Actions

    private func selectItem(_ item: ClipboardItem) {
        onItemSelected?(item)
    }
}

// MARK: - Visual Effect View

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
