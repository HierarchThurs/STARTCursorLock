import AppKit
import CursorLockKit

enum Appearance: String, CaseIterable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    /// 为 `nil` 时由系统决定外观。
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// 用户设置。修改后立即写入 `UserDefaults` 并通知 `onChange`。
final class AppSettings: ObservableObject {
    private enum Key: String {
        case limitsAutomatically, isPaused, appearance, aspectRatio, edgeOffsets, alwaysLimits, menuDwellTime
        case showsBorder, showsDebugInfo, isLoggingEnabled, logSizeLimit
    }

    static let menuDwellTimeRange: ClosedRange<TimeInterval> = 0...60
    static let logSizeLimitRange: ClosedRange<Double> = 10...1000

    @Published var limitsAutomatically: Bool { didSet { save(limitsAutomatically, for: .limitsAutomatically) } }
    @Published var isPaused: Bool { didSet { save(isPaused, for: .isPaused) } }
    @Published var appearance: Appearance { didSet { save(appearance.rawValue, for: .appearance) } }
    @Published var aspectRatio: AspectRatio { didSet { save(encoding: aspectRatio, for: .aspectRatio) } }
    @Published var edgeOffsets: EdgeOffsets { didSet { save(encoding: edgeOffsets, for: .edgeOffsets) } }
    /// 打开 START 菜单时也不放行鼠标。
    @Published var alwaysLimits: Bool { didSet { save(alwaysLimits, for: .alwaysLimits) } }
    @Published var menuDwellTime: TimeInterval { didSet { save(menuDwellTime, for: .menuDwellTime) } }
    @Published var showsBorder: Bool { didSet { save(showsBorder, for: .showsBorder) } }
    @Published var showsDebugInfo: Bool { didSet { save(showsDebugInfo, for: .showsDebugInfo) } }
    @Published var isLoggingEnabled: Bool { didSet { save(isLoggingEnabled, for: .isLoggingEnabled) } }
    /// 单位为 MB。
    @Published var logSizeLimit: Double { didSet { save(logSizeLimit, for: .logSizeLimit) } }

    var onChange: () -> Void = {}
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.limitsAutomatically.rawValue: true, Key.menuDwellTime.rawValue: 3, Key.logSizeLimit.rawValue: 10
        ])
        func bool(_ key: Key) -> Bool { defaults.bool(forKey: key.rawValue) }
        limitsAutomatically = bool(.limitsAutomatically)
        isPaused = bool(.isPaused)
        appearance = defaults.string(forKey: Key.appearance.rawValue).flatMap(Appearance.init) ?? .system
        aspectRatio = defaults.decodedValue(forKey: Key.aspectRatio.rawValue) ?? AspectRatio()
        edgeOffsets = defaults.decodedValue(forKey: Key.edgeOffsets.rawValue) ?? EdgeOffsets()
        alwaysLimits = bool(.alwaysLimits)
        menuDwellTime = defaults.double(forKey: Key.menuDwellTime.rawValue)
        showsBorder = bool(.showsBorder)
        showsDebugInfo = bool(.showsDebugInfo)
        isLoggingEnabled = bool(.isLoggingEnabled)
        logSizeLimit = defaults.double(forKey: Key.logSizeLimit.rawValue)
    }

    /// 在限制与暂停之间切换。自动限制关闭时会重新开启。
    func toggleLimit() {
        if limitsAutomatically && !isPaused {
            isPaused = true
        } else {
            limitsAutomatically = true
            isPaused = false
        }
    }

    private func save(_ value: Any, for key: Key) {
        defaults.set(value, forKey: key.rawValue)
        onChange()
    }

    private func save(encoding value: some Encodable, for key: Key) {
        defaults.set(encoding: value, forKey: key.rawValue)
        onChange()
    }
}

extension UserDefaults {
    func decodedValue<Value: Decodable>(forKey key: String) -> Value? {
        data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    func set(encoding value: some Encodable, forKey key: String) {
        set(try? JSONEncoder().encode(value), forKey: key)
    }
}
