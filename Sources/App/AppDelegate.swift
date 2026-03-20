import AppKit
import SwiftUI

/// 应用代理 - 管理菜单栏、浮动面板和应用生命周期
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: FloatingPanel?
    private var settingsWindow: NSWindow?
    private let monitor = ClipboardMonitor.shared
    private let hotKeyService = HotKeyService.shared

    /// Guard against toggling the panel while it is animating or mid-render
    private var isTogglingPanel = false

    // MARK: - Application Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 设置为 accessory app（不在 Dock 显示）
        NSApp.setActivationPolicy(.accessory)

        // 设置菜单栏图标
        setupStatusItem()

        // 设置浮动面板
        setupPanel()

        // 注册全局快捷键
        setupHotKey()

        // 检查辅助功能权限
        PasteService.shared.checkAccessibilityPermission()

        // 开始监控剪切板
        monitor.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
        hotKeyService.unregister()
    }

    // MARK: - Status Bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "clipboard",
                accessibilityDescription: "Posta"
            )
            button.action = #selector(statusItemClicked(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePanel()
            return
        }

        if event.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePanel()
        }
    }

    // MARK: - Context Menu

    private func showContextMenu() {
        let menu = NSMenu()

        menu.addItem(
            NSMenuItem(title: "Show History", action: #selector(showPanel), keyEquivalent: "")
        )
        menu.addItem(NSMenuItem.separator())
        menu.addItem(
            NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        )
        menu.addItem(NSMenuItem.separator())
        menu.addItem(
            NSMenuItem(
                title: "Clear History", action: #selector(clearHistory), keyEquivalent: ""
            )
        )
        menu.addItem(NSMenuItem.separator())
        menu.addItem(
            NSMenuItem(title: "Quit Posta", action: #selector(quitApp), keyEquivalent: "q")
        )

        for item in menu.items {
            item.target = self
        }

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: - Panel Management

    private func setupPanel() {
        panel = FloatingPanel()
        let historyView = ClipboardHistoryView(
            onItemSelected: { [weak self] item in
                self?.handleItemSelected(item)
            },
            onDismiss: { [weak self] in
                self?.hidePanel()
            }
        )
        panel?.contentView = NSHostingView(rootView: historyView)
    }

    /// Handle item selection: close panel, copy to clipboard, then paste
    private func handleItemSelected(_ item: ClipboardItem) {
        // 1. Close panel so the previous app regains focus
        hidePanel()

        // 2. Copy content to clipboard
        monitor.copyToClipboard(item)

        // 3. Wait for focus to return to the previous app, then Cmd+V
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            PasteService.shared.simulatePaste()
        }
    }

    private func togglePanel() {
        guard !isTogglingPanel else { return }
        if let panel = panel, panel.isVisible {
            hidePanel()
        } else {
            showPanelNearStatusItem()
        }
    }

    @objc private func showPanel() {
        showPanelNearStatusItem()
    }

    private func showPanelNearStatusItem() {
        guard !isTogglingPanel else { return }
        guard let panel = panel, let button = statusItem.button else { return }
        guard let buttonWindow = button.window else {
            // Fallback: show at mouse location if window not available
            showPanelAtMouseLocation()
            return
        }
        let buttonFrame = buttonWindow.frame

        let panelWidth = AppConstants.panelWidth
        let panelHeight = AppConstants.panelHeight

        let x = buttonFrame.origin.x + buttonFrame.width / 2 - panelWidth / 2
        let y = buttonFrame.origin.y - panelHeight - 4

        // Load data before showing the panel to avoid mutating @Published mid-render
        monitor.loadHistory()

        panel.setFrame(
            NSRect(x: x, y: y, width: panelWidth, height: panelHeight),
            display: true
        )
        panel.makeKeyAndOrderFront(nil)

        // Post notification after a brief delay so SwiftUI can finish its layout pass
        isTogglingPanel = true
        DispatchQueue.main.async { [weak self] in
            NotificationCenter.default.post(name: ClipboardHistoryView.panelDidOpenNotification, object: nil)
            self?.isTogglingPanel = false
        }
    }

    private func showPanelAtMouseLocation() {
        guard !isTogglingPanel else { return }
        guard let panel = panel else { return }
        let mouseLocation = NSEvent.mouseLocation

        let panelWidth = AppConstants.panelWidth
        let panelHeight = AppConstants.panelHeight

        // Find the screen containing the mouse
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
        let screenFrame = screen.visibleFrame

        var x = mouseLocation.x - panelWidth / 2
        var y = mouseLocation.y - panelHeight

        x = max(screenFrame.minX, min(x, screenFrame.maxX - panelWidth))
        y = max(screenFrame.minY, min(y, screenFrame.maxY - panelHeight))

        // Load data before showing the panel to avoid mutating @Published mid-render
        monitor.loadHistory()

        panel.setFrame(
            NSRect(x: x, y: y, width: panelWidth, height: panelHeight),
            display: true
        )
        panel.makeKeyAndOrderFront(nil)

        // Post notification after a brief delay so SwiftUI can finish its layout pass
        isTogglingPanel = true
        DispatchQueue.main.async { [weak self] in
            NotificationCenter.default.post(name: ClipboardHistoryView.panelDidOpenNotification, object: nil)
            self?.isTogglingPanel = false
        }
    }

    private func hidePanel() {
        guard !isTogglingPanel else { return }
        isTogglingPanel = true
        panel?.orderOut(nil)
        // Allow the next toggle after the current run loop iteration completes
        DispatchQueue.main.async { [weak self] in
            self?.isTogglingPanel = false
        }
    }

    // MARK: - Hot Key

    private func setupHotKey() {
        hotKeyService.onHotKeyPressed = { [weak self] in
            guard let self = self else { return }
            guard !self.isTogglingPanel else { return }
            if let panel = self.panel, panel.isVisible {
                self.hidePanel()
            } else {
                self.showPanelAtMouseLocation()
            }
        }
        hotKeyService.register()
    }

    // MARK: - Actions

    @objc private func openSettings() {
        // Reuse existing settings window if already open
        if let existing = settingsWindow, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let settingsView = SettingsView()
        let hostingView = NSHostingView(rootView: settingsView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 450, height: 400),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentView = hostingView
        window.title = "Posta Settings"
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        settingsWindow = window
    }

    @objc private func clearHistory() {
        monitor.clearAll(keepFavorites: true)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

// MARK: - Floating Panel (Non-activating NSPanel)

final class FloatingPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(
                x: 0, y: 0,
                width: AppConstants.panelWidth,
                height: AppConstants.panelHeight
            ),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }
}
