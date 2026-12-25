import Carbon
import Combine
import Foundation

/// 注册并响应全局快捷键。
final class HotKeyCenter: ObservableObject {
    enum Action: UInt32, CaseIterable, Codable {
        case toggleLimit = 1, emergencyRelease, quit

        var title: String {
            switch self {
            case .toggleLimit: "暂停或恢复限制"
            case .emergencyRelease: "紧急解除"
            case .quit: "退出应用"
            }
        }
    }

    static let defaultShortcuts: [Action: Shortcut] = [
        .toggleLimit: Shortcut(keyCode: kVK_ANSI_L, keyName: "L"),
        .emergencyRelease: Shortcut(keyCode: kVK_ANSI_U, keyName: "U"),
        .quit: Shortcut(keyCode: kVK_ANSI_Q, keyName: "Q")
    ]
    private static let storageKey = "shortcuts"
    /// 四字符代码 “SCLK”，用于区分本应用注册的快捷键。
    private static let signature: OSType = 0x53434C4B

    private nonisolated static let eventHandler: EventHandlerUPP = { _, event, context in
        var id = EventHotKeyID()
        guard let context,
              GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr else { return OSStatus(eventNotHandledErr) }
        let center = Unmanaged<HotKeyCenter>.fromOpaque(context).takeUnretainedValue()
        let rawAction = id.id
        MainActor.assumeIsolated {
            if let action = Action(rawValue: rawAction) { center.onAction(action) }
        }
        return noErr
    }

    var onAction: (Action) -> Void = { _ in }
    var onChange: () -> Void = {}
    @Published private(set) var shortcuts: [Action: Shortcut]
    /// 已被其他应用占用、注册失败的操作。
    @Published private(set) var conflicts = Set<Action>()
    /// 正在录入新快捷键的操作。录入期间停用全局快捷键，使设置窗口能收到已有的组合。
    @Published var recordingAction: Action? {
        didSet {
            guard recordingAction != oldValue else { return }
            recordingAction == nil ? register() : unregister()
        }
    }
    private let defaults: UserDefaults
    private var registrations: [EventHotKeyRef] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        shortcuts = Self.defaultShortcuts.merging(defaults.decodedValue(forKey: Self.storageKey) ?? [:]) { $1 }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), Self.eventHandler, 1, &eventType,
                            Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// 修改快捷键。成功时返回 `nil`，否则保留原快捷键并返回原因。
    func assign(_ shortcut: Shortcut, to action: Action) -> String? {
        if let issue = shortcut.issue { return issue }
        if let other = shortcuts.first(where: { $0.key != action && $0.value == shortcut })?.key {
            return "\(shortcut.label) 已用于「\(other.title)」。"
        }
        let previous = shortcuts[action]
        shortcuts[action] = shortcut
        register()
        if conflicts.contains(action) {
            shortcuts[action] = previous
            register()
            return "\(shortcut.label) 已被其他应用占用，请换一个。"
        }
        defaults.set(encoding: shortcuts, forKey: Self.storageKey)
        return nil
    }

    func resetToDefaults() {
        shortcuts = Self.defaultShortcuts
        defaults.removeObject(forKey: Self.storageKey)
        register()
    }

    func register() {
        unregister()
        conflicts = Set(shortcuts.filter { !register($0.value, for: $0.key) }.keys)
        onChange()
    }

    /// 以独占方式注册。只有其他应用同样以独占方式注册时，系统才会报告冲突。
    private func register(_ shortcut: Shortcut, for action: Action) -> Bool {
        var registration: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: action.rawValue)
        guard RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id, GetApplicationEventTarget(),
                                  OptionBits(kEventHotKeyExclusive), &registration) == noErr,
              let registration else { return false }
        registrations.append(registration)
        return true
    }

    private func unregister() {
        registrations.forEach { UnregisterEventHotKey($0) }
        registrations.removeAll()
    }
}
