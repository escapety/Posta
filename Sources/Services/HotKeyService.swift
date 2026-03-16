import AppKit
import Carbon

/// 快捷键修饰键选项
enum HotKeyModifier: String, CaseIterable {
    case shiftAlt = "Shift+Alt"
    case shiftCmd = "Shift+Cmd"
    case ctrlCmd = "Ctrl+Cmd"
    case ctrlAlt = "Ctrl+Alt"
    case ctrlShift = "Ctrl+Shift"

    var carbonModifiers: UInt32 {
        switch self {
        case .shiftAlt:   return UInt32(shiftKey | optionKey)
        case .shiftCmd:   return UInt32(shiftKey | cmdKey)
        case .ctrlCmd:    return UInt32(controlKey | cmdKey)
        case .ctrlAlt:    return UInt32(controlKey | optionKey)
        case .ctrlShift:  return UInt32(controlKey | shiftKey)
        }
    }

    var displayName: String {
        switch self {
        case .shiftAlt:   return "Shift + Option + V"
        case .shiftCmd:   return "Shift + Cmd + V"
        case .ctrlCmd:    return "Ctrl + Cmd + V"
        case .ctrlAlt:    return "Ctrl + Option + V"
        case .ctrlShift:  return "Ctrl + Shift + V"
        }
    }
}

/// 全局快捷键服务 - 使用 Carbon API，支持配置修饰键
final class HotKeyService {
    static let shared = HotKeyService()

    private var hotKeyRef: EventHotKeyRef?
    private static var eventHandler: EventHandlerRef?

    /// 快捷键触发回调
    var onHotKeyPressed: (() -> Void)?

    /// 当前使用的修饰键组合
    var currentModifier: HotKeyModifier {
        let raw = UserDefaults.standard.string(forKey: "hotKeyModifier") ?? ""
        return HotKeyModifier(rawValue: raw) ?? .shiftAlt
    }

    private init() {}

    /// 注册全局快捷键
    func register() {
        // 先清理已有注册
        unregister()

        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = OSType(0x4D504800)  // "MPH\0"
        hotKeyID.id = 1

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let handlerBlock: EventHandlerUPP = { _, event, _ -> OSStatus in
            HotKeyService.shared.onHotKeyPressed?()
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            handlerBlock,
            1,
            &eventType,
            nil,
            &HotKeyService.eventHandler
        )

        RegisterEventHotKey(
            UInt32(kVK_ANSI_V),
            currentModifier.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    /// 注销快捷键
    func unregister() {
        if let hotKeyRef = hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let handler = HotKeyService.eventHandler {
            RemoveEventHandler(handler)
            HotKeyService.eventHandler = nil
        }
    }

    /// 更改修饰键并重新注册
    func changeModifier(_ modifier: HotKeyModifier) {
        UserDefaults.standard.set(modifier.rawValue, forKey: "hotKeyModifier")
        register()
    }
}
