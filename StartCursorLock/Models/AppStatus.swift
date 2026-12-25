import Combine

/// 当前不限制鼠标的原因。
enum LimitBlocker: String {
    case permissionMissing = "缺少辅助功能权限"
    case emergencyKeyConflict = "紧急解除快捷键被占用，未启用限制"
    case turnedOff = "自动限制已关闭"
    case paused = "已暂停"
}

/// 供菜单和设置页显示的运行状态，不持久化。
final class AppStatus: ObservableObject {
    @Published var blocker: LimitBlocker?
    /// START 主程序是否在运行，与是否进入游戏无关。
    @Published var isLauncherRunning = false

    static func launcherTitle(isRunning: Bool) -> String { isRunning ? "已检测到 START" : "未检测到 START" }
}
