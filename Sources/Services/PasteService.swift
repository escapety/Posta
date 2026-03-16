import AppKit
import Foundation

/// 输入服务 - 通过 CGEvent 模拟键盘输入，直接将文本打入前台应用
final class PasteService {
    static let shared = PasteService()

    /// CGEventKeyboardSetUnicodeString 单次最大字符数
    private let maxCharsPerEvent = 20

    private init() {}

    /// 检查辅助功能权限，如未授权则提示用户
    func checkAccessibilityPermission() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeRetainedValue(): true]
        let trusted = AXIsProcessTrustedWithOptions(options)
        if !trusted {
            print("[PasteService] Accessibility permission not granted.")
        }
    }

    /// 直接输入文本到前台应用（不使用剪切板，不需要 Cmd+V）
    /// 通过 CGEventKeyboardSetUnicodeString 发送 Unicode 字符，支持中文等任意字符
    func typeText(_ text: String) {
        guard AXIsProcessTrusted() else {
            print("[PasteService] Cannot type text: Accessibility permission not granted.")
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let source = CGEventSource(stateID: .hidSystemState)
            let utf16Chars = Array(text.utf16)

            // CGEventKeyboardSetUnicodeString has a buffer limit,
            // so we send in chunks of maxCharsPerEvent
            var offset = 0
            while offset < utf16Chars.count {
                let end = min(offset + self.maxCharsPerEvent, utf16Chars.count)
                let chunk = Array(utf16Chars[offset..<end])

                guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                      let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
                else {
                    print("[PasteService] Failed to create CGEvent")
                    return
                }

                chunk.withUnsafeBufferPointer { buffer in
                    keyDown.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: buffer.baseAddress!)
                    keyUp.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: buffer.baseAddress!)
                }

                keyDown.post(tap: .cghidEventTap)
                keyUp.post(tap: .cghidEventTap)

                offset = end
            }
        }
    }

    /// 回退方案：通过模拟 Cmd+V 粘贴（用于图片等无法直接输入的内容）
    func simulatePaste() {
        guard AXIsProcessTrusted() else {
            print("[PasteService] Cannot simulate paste: Accessibility permission not granted.")
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let source = CGEventSource(stateID: .hidSystemState)

            guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
                  let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
            else {
                print("[PasteService] Failed to create CGEvent for paste simulation")
                return
            }

            keyDown.flags = .maskCommand
            keyUp.flags = .maskCommand

            keyDown.post(tap: .cghidEventTap)
            keyUp.post(tap: .cghidEventTap)
        }
    }
}
