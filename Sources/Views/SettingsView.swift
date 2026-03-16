import SwiftUI

/// 设置页面
struct SettingsView: View {
    @AppStorage("maxHistoryCount") private var maxHistoryCount = AppConstants.maxHistoryCount
    @AppStorage("pollingInterval") private var pollingInterval = AppConstants.pollingInterval
    @AppStorage("showInDock") private var showInDock = false
    @AppStorage("hotKeyModifier") private var hotKeyModifier = HotKeyModifier.shiftAlt.rawValue

    @State private var showClearConfirmation = false
    @State private var showClearAllConfirmation = false

    private var selectedModifier: HotKeyModifier {
        HotKeyModifier(rawValue: hotKeyModifier) ?? .shiftAlt
    }

    var body: some View {
        Form {
            Section("General") {
                Toggle("Show in Dock", isOn: $showInDock)
                    .onChange(of: showInDock) { newValue in
                        setDockVisibility(newValue)
                    }
            }

            Section("History") {
                Picker("Max History Items", selection: $maxHistoryCount) {
                    Text("50").tag(50)
                    Text("100").tag(100)
                    Text("200").tag(200)
                    Text("500").tag(500)
                    Text("1000").tag(1000)
                }

                Picker("Polling Interval", selection: $pollingInterval) {
                    Text("0.3s (Fast)").tag(0.3)
                    Text("0.5s (Default)").tag(0.5)
                    Text("1.0s (Power Saving)").tag(1.0)
                }
                .onChange(of: pollingInterval) { _ in
                    ClipboardMonitor.shared.restart()
                }
            }

            Section("Shortcut") {
                Picker("Toggle History Panel", selection: $hotKeyModifier) {
                    ForEach(HotKeyModifier.allCases, id: \.rawValue) { modifier in
                        Text(modifier.displayName).tag(modifier.rawValue)
                    }
                }
                .onChange(of: hotKeyModifier) { newValue in
                    if let modifier = HotKeyModifier(rawValue: newValue) {
                        HotKeyService.shared.changeModifier(modifier)
                    }
                }

                HStack {
                    Text("Quick Select")
                    Spacer()
                    Text("Press 1-9 in history panel")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }

            Section("Data") {
                Button("Clear History (Keep Favorites)") {
                    showClearConfirmation = true
                }

                Button("Clear Everything") {
                    showClearAllConfirmation = true
                }
                .foregroundColor(.red)
            }

            Section("About") {
                HStack {
                    Text("Posta")
                    Spacer()
                    Text("v1.0.0")
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("Data Location")
                    Spacer()
                    Text(AppConstants.appSupportDirectory.path)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 450, height: 420)
        .padding()
        .alert("Clear History", isPresented: $showClearConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Clear", role: .destructive) {
                ClipboardMonitor.shared.clearAll(keepFavorites: true)
            }
        } message: {
            Text("Remove all clipboard history except favorites? This cannot be undone.")
        }
        .alert("Clear Everything", isPresented: $showClearAllConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Everything", role: .destructive) {
                ClipboardMonitor.shared.clearAll(keepFavorites: false)
            }
        } message: {
            Text("Remove ALL clipboard history including favorites? This cannot be undone.")
        }
    }

    private func setDockVisibility(_ show: Bool) {
        if show {
            NSApp.setActivationPolicy(.regular)
        } else {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
