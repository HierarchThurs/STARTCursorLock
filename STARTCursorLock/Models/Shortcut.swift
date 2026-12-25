import AppKit
import Carbon

/// 一组全局快捷键，使用 Carbon 的键码和修饰键。
struct Shortcut: Codable, Equatable {
    private static let modifierKeys: [(mask: Int, flag: NSEvent.ModifierFlags, symbol: String)] = [
        (controlKey, .control, "⌃"), (optionKey, .option, "⌥"), (shiftKey, .shift, "⇧"), (cmdKey, .command, "⌘")
    ]

    private static let specialKeys = [
        kVK_Space: "空格", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"
    ]

    let keyCode: UInt32
    let modifiers: UInt32
    /// 录入时按当前键盘布局得到的按键名称。
    let keyName: String

    /// 创建由 Control、Option、Shift 与指定按键组成的快捷键。
    init(keyCode: Int, keyName: String) {
        self.keyCode = UInt32(keyCode)
        modifiers = UInt32(controlKey | optionKey | shiftKey)
        self.keyName = keyName
    }

    init(event: NSEvent) {
        keyCode = UInt32(event.keyCode)
        modifiers = Self.modifierKeys.reduce(0) {
            event.modifierFlags.contains($1.flag) ? $0 | UInt32($1.mask) : $0
        }
        keyName = Self.specialKeys[Int(event.keyCode)] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? "?"
    }

    var label: String { Self.modifierKeys.filter { contains($0.mask) }.map(\.symbol).joined() + keyName }

    /// 是否为不带修饰键的 Esc，录入时用于取消。
    var isEscape: Bool { Int(keyCode) == kVK_Escape && modifiers == 0 }

    /// 不能用作全局快捷键的原因，可用时为 `nil`。
    var issue: String? {
        if Self.modifierKeys.filter({ contains($0.mask) }).count < 2 { return "请至少使用两个修饰键（⌃ ⌥ ⇧ ⌘）。" }
        if contains(controlKey) && contains(cmdKey) { return "⌃⌘ 是 START 解锁鼠标的组合键，请换一个。" }
        return isReservedBySystem ? "\(label) 已用于系统快捷键，请换一个。" : nil
    }

    private func contains(_ modifier: Int) -> Bool { modifiers & UInt32(modifier) != 0 }

    private var isReservedBySystem: Bool {
        var result: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&result) == noErr,
              let hotKeys = result?.takeRetainedValue() as? [[String: Any]] else { return false }
        let modifierMask = controlKey | optionKey | shiftKey | cmdKey
        return hotKeys.contains {
            $0[kHISymbolicHotKeyEnabled] as? Bool == true
                && $0[kHISymbolicHotKeyCode] as? Int == Int(keyCode)
                && ($0[kHISymbolicHotKeyModifiers] as? Int ?? 0) & modifierMask == Int(modifiers)
        }
    }
}
