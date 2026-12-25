import AppKit
import CursorLockKit

/// 游戏窗口的识别结果。只有 `playing` 状态允许限制鼠标。
enum GameState {
    enum WaitingReason: String {
        case gameInactive = "等待游戏进入前台"
        case permissionMissing = "缺少辅助功能权限"
        case windowMissing = "等待游戏窗口"
        case notFullScreen = "等待游戏全屏"
        case unreadable = "无法读取游戏控件"
        case loading = "等待游戏加载"
        case panelOpen = "设置、弹窗或窗口过渡中"
        case menuIconHovered = "已停留在菜单图标，暂时放行"
        case noMargin = "无黑边或区域无效"
        case settling = "等待窗口稳定"
        case confirming = "正在核对游戏区域"
    }

    case waiting(WaitingReason)
    case playing(GameRegion, processID: pid_t, display: CGRect)

    var region: GameRegion? {
        if case .playing(let region, _, _) = self { region } else { nil }
    }

    var summary: String {
        switch self {
        case .waiting(let reason): reason.rawValue
        case .playing(let region, let processID, let display):
            "STGame \(processID) · 窗口 \(region.window.summary) · 显示器 \(display.summary) · \(region.scale.summary)×"
        }
    }
}

/// 监视 START 的游戏窗口，识别是否正在全屏显示游戏画面。
///
/// 游戏不在前台时只等待系统通知；位于前台时，在辅助功能通知之外定时复核。
final class GameMonitor: NSObject {
    static let launcherBundleID = "com.tencent.start.mac.Start"
    static let gameBundleID = "com.tencent.start.mac.Start.STGame"

    struct Configuration: Equatable {
        var aspectRatio = AspectRatio()
        var offsets = EdgeOffsets()
        var alwaysLimits = false
        var menuDwellTime: TimeInterval = 3
    }

    private enum Interval {
        /// START 展开侧栏时不一定发送布局通知，因此需要定时复核。
        static let polling = Duration.milliseconds(500)
        static let settling = Duration.milliseconds(120)
        static let layoutChange = Duration.milliseconds(20)
        /// 切换全屏空间的动画时长。
        static let spaceTransition = Duration.milliseconds(800)
    }

    /// 会使窗口状态不可信的系统事件，成对出现。
    private static let suspensions: [(begin: Notification.Name, end: Notification.Name)] = [
        (NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification),
        (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification),
        (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification)
    ]
    private static let lockSuspension = (begin: Notification.Name("com.apple.screenIsLocked"),
                                         end: Notification.Name("com.apple.screenIsUnlocked"))

    private static let windowNotifications = [
        kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification, kAXWindowCreatedNotification,
        kAXUIElementDestroyedNotification, kAXWindowMiniaturizedNotification, kAXWindowResizedNotification,
        kAXWindowMovedNotification, kAXSheetCreatedNotification, kAXMenuOpenedNotification, kAXLayoutChangedNotification
    ]

    /// 每次复核后调用，状态未变化时也会调用。
    var onChange: (GameState) -> Void = { _ in }
    var configuration = Configuration() {
        didSet {
            menuPolicy.alwaysLimits = configuration.alwaysLimits
            menuPolicy.dwellTime = configuration.menuDwellTime
            if configuration.aspectRatio != oldValue.aspectRatio || configuration.offsets != oldValue.offsets { candidate = nil }
        }
    }
    /// 最近一次读取的游戏窗口。
    private(set) var window: WindowSnapshot?
    private(set) var isPanelOpen = false

    private var processID: pid_t?
    private var observer: AccessibilityObserver?
    private var polling: Task<Void, Never>?
    private var pendingRefresh: Task<Void, Never>?
    private var activeSuspensions = Set<Notification.Name>()
    private var menuPolicy = MenuReleasePolicy()
    /// 上次复核得到的区域。连续两次一致才认为窗口已稳定。
    private var candidate: GameRegion?
    /// 已显示过游戏画面的进程。始终限制时，该进程之后打开侧栏也不放行。
    private var enteredProcessID: pid_t?

    func start() {
        // 对系统级元素设置的超时适用于本进程的全部请求，避免游戏无响应时阻塞主线程。
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.1)
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            workspace.addObserver(self, selector: #selector(applicationDidChange), name: name, object: nil)
        }
        workspace.addObserver(self, selector: #selector(activeSpaceDidChange),
                              name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screenParametersDidChange),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for (begin, end) in Self.suspensions {
            workspace.addObserver(self, selector: #selector(suspensionDidBegin), name: begin, object: nil)
            workspace.addObserver(self, selector: #selector(suspensionDidEnd), name: end, object: nil)
        }
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(self, selector: #selector(suspensionDidBegin), name: Self.lockSuspension.begin, object: nil)
        distributed.addObserver(self, selector: #selector(suspensionDidEnd), name: Self.lockSuspension.end, object: nil)
        refresh()
    }

    /// 立即复核游戏窗口。
    func refresh() {
        let state = evaluate()
        if case .waiting(let reason) = state, reason != .confirming { candidate = nil }
        onChange(state)
    }

    // MARK: - 系统通知

    @objc private func applicationDidChange(_ notification: Notification) {
        let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if application?.bundleIdentifier != Self.gameBundleID {
            // 其他应用的启停和切换只在游戏位于前台时才可能影响限制。
            guard processID != nil, notification.name != NSWorkspace.didTerminateApplicationNotification else { return }
        }
        environmentDidChange()
        if notification.name == NSWorkspace.didActivateApplicationNotification { refreshAfterSpaceTransition() }
    }

    @objc private func activeSpaceDidChange(_ notification: Notification) {
        environmentDidChange()
        refreshAfterSpaceTransition()
    }

    @objc private func screenParametersDidChange(_ notification: Notification) { environmentDidChange() }

    @objc private func suspensionDidBegin(_ notification: Notification) {
        activeSuspensions.insert(notification.name)
        environmentDidChange()
    }

    @objc private func suspensionDidEnd(_ notification: Notification) {
        for (begin, end) in Self.suspensions + [Self.lockSuspension] where end == notification.name {
            activeSuspensions.remove(begin)
        }
        environmentDidChange()
    }

    private func environmentDidChange() {
        menuPolicy.reset()
        invalidate()
    }

    /// 切换空间的通知可能早于前台应用更新，动画结束后再确认一次。
    private func refreshAfterSpaceTransition() {
        Task { [weak self] in
            try? await Task.sleep(for: Interval.spaceTransition)
            if let self, processID == nil { refresh() }
        }
    }

    private func windowDidChange(_ notification: String) {
        // 仅控件增减时直接复核，不先放行，否则始终限制会反复短暂失效。
        if candidate != nil && [kAXLayoutChangedNotification, kAXUIElementDestroyedNotification].contains(notification) {
            refresh(after: Interval.layoutChange)
        } else {
            invalidate()
        }
    }

    // MARK: - 复核

    /// 立即放行，等待窗口稳定后复核。
    private func invalidate() {
        candidate = nil
        onChange(.waiting(.settling))
        refresh(after: Interval.settling)
    }

    private func refresh(after delay: Duration) {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { self?.refresh() }
        }
    }

    private func track(_ newProcessID: pid_t?) {
        guard processID != newProcessID else { return }
        observer?.invalidate()
        observer = nil
        polling?.cancel()
        polling = nil
        window = nil
        processID = newProcessID
        guard let newProcessID else { return }
        observer = AccessibilityObserver(processID: newProcessID, notifications: Self.windowNotifications) { [weak self] in
            self?.windowDidChange($0)
        }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Interval.polling)
                if !Task.isCancelled { self?.refresh() }
            }
        }
    }

    private func evaluate() -> GameState {
        guard activeSuspensions.isEmpty, let game = NSWorkspace.shared.frontmostApplication,
              game.bundleIdentifier == Self.gameBundleID, game.isActive, !game.isHidden else {
            track(nil)
            return .waiting(.gameInactive)
        }
        // 未授权时订阅通知会失败，等授权后再开始跟踪。
        guard AXIsProcessTrusted() else {
            track(nil)
            return .waiting(.permissionMissing)
        }
        let processID = game.processIdentifier
        track(processID)
        guard let element = AXUIElementCreateApplication(processID).focusedWindow else { return .waiting(.windowMissing) }
        let window = WindowSnapshot(element)
        self.window = window
        guard window.isFullScreenMainWindow, let frame = window.frame else { return .waiting(.notFullScreen) }
        guard let descriptors = window.controls, let screen = NSScreen.containing(frame) else { return .waiting(.unreadable) }

        let controls = GameControls(descriptors)
        isPanelOpen = controls.hasPanel
        if controls.isShowingGame { enteredProcessID = processID }
        let ignoresPanel = configuration.alwaysLimits && enteredProcessID == processID

        let now = ProcessInfo.processInfo.systemUptime
        let pointer = controls.expandedMenuIcon == nil ? .zero : CGEvent(source: nil)?.location ?? .zero
        let isReleased = menuPolicy.shouldRelease(for: controls, pointer: pointer, at: now)
        if let delay = menuPolicy.timeUntilRelease(at: now) { refresh(after: .seconds(delay)) }

        guard !isReleased, controls.isShowingGame || ignoresPanel,
              frame.fills(screen.displayBounds, topInset: screen.topInset) else {
            if menuPolicy.hasDwelled { return .waiting(.menuIconHovered) }
            return .waiting(controls.hasPanel || controls.isShowingGame ? .panelOpen : .loading)
        }
        if let candidate, candidate.window == frame, candidate.scale == screen.backingScaleFactor {
            return .playing(candidate, processID: processID, display: screen.displayBounds)
        }
        guard let region = GameRegion(window: frame, scale: screen.backingScaleFactor,
                                      aspectRatio: configuration.aspectRatio, offsets: configuration.offsets),
              region.hasMargin else { return .waiting(.noMargin) }
        candidate = region
        return .waiting(.confirming)
    }
}
