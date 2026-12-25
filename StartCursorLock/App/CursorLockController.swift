import AppKit
import CursorLockKit

/// 汇总设置、权限、快捷键和游戏状态，决定是否限制鼠标，并同步边框、界面状态和日志。
///
/// 所有变化最终都经由 `GameMonitor.refresh()` 触发 `update()`，保证只有一条更新路径。
final class CursorLockController {
    private let settings: AppSettings
    private let status: AppStatus
    private let permission: AccessibilityPermission
    private let hotKeys: HotKeyCenter
    private let log: RollingLog
    private let monitor = GameMonitor()
    private let eventTap = CursorEventTap()
    private let overlay = RegionOverlay()
    private var launcherObservation: NSKeyValueObservation?
    private var gameState = GameState.waiting(.gameInactive)
    private var isArmed = false
    /// 事件拦截超时后只自动恢复一次，再次超时则暂停限制。
    private var hasRecoveredFromTimeout = false

    init(settings: AppSettings, status: AppStatus, permission: AccessibilityPermission,
         hotKeys: HotKeyCenter, log: RollingLog) {
        self.settings = settings
        self.status = status
        self.permission = permission
        self.hotKeys = hotKeys
        self.log = log
    }

    func start() {
        log.header = { [unowned self] in "\(SystemReport.environment)\n设置 \(settingsSummary)" }
        hotKeys.onAction = { [unowned self] in perform($0) }
        hotKeys.onChange = { [unowned self] in settingsDidChange() }
        settings.onChange = { [unowned self] in settingsDidChange() }
        permission.onChange = { [unowned self] in permissionDidChange() }
        eventTap.onInterruption = { [unowned self] in handle($0) }
        monitor.onChange = { [unowned self] in
            gameState = $0
            update()
        }
        launcherObservation = NSWorkspace.shared.observe(\.runningApplications, options: .initial) { [unowned self] _, _ in
            MainActor.assumeIsolated { updateLauncherStatus() }
        }
        hotKeys.register()
        monitor.start()
    }

    // MARK: - 响应变化

    private func perform(_ action: HotKeyCenter.Action) {
        log.write(action.title, category: "快捷键")
        switch action {
        case .toggleLimit: settings.toggleLimit()
        case .emergencyRelease: settings.isPaused = true
        case .quit: NSApp.terminate(nil)
        }
    }

    private func settingsDidChange() {
        log.configure(isEnabled: settings.isLoggingEnabled, sizeLimit: Int(settings.logSizeLimit * 1_000_000))
        log.writeIfChanged(settingsSummary, category: "设置")
        // 先放行再读取窗口状态，紧急解除不受游戏响应速度影响。
        updateArming()
        monitor.configuration = .init(aspectRatio: settings.aspectRatio, offsets: settings.edgeOffsets,
                                      alwaysLimits: settings.alwaysLimits, menuDwellTime: settings.menuDwellTime)
        monitor.refresh()
    }

    private func permissionDidChange() {
        // 授权被撤销后原有的事件拦截永久失效，重新授权时需要重建。
        if !permission.isGranted { eventTap.invalidate() }
        monitor.refresh()
    }

    private func updateLauncherStatus() {
        let isRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: GameMonitor.launcherBundleID).isEmpty
        guard status.isLauncherRunning != isRunning else { return }
        status.isLauncherRunning = isRunning
        log.write(isRunning ? "主程序运行中" : "主程序已退出", category: "START")
    }

    private func handle(_ interruption: CursorEventTap.Interruption) {
        permission.refresh()
        guard isArmed else { return }
        log.write("鼠标拦截中断：\(interruption.rawValue)", category: "错误")
        if interruption == .timeout && !hasRecoveredFromTimeout {
            hasRecoveredFromTimeout = true
            eventTap.resume()
            monitor.refresh()
        } else {
            settings.isPaused = true
        }
    }

    // MARK: - 更新

    private func update() {
        permission.refresh()
        updateArming()
        let region = gameState.region
        guard eventTap.setRegion(isArmed ? region : nil) else {
            log.write("系统拒绝拦截鼠标事件", category: "错误")
            settings.isPaused = true
            return
        }
        updateOverlay(for: region)
        recordState()
    }

    private func updateArming() {
        let blocker = currentBlocker
        if status.blocker != blocker { status.blocker = blocker }
        guard isArmed != (blocker == nil) else { return }
        isArmed.toggle()
        hasRecoveredFromTimeout = false
        isArmed ? eventTap.resume() : eventTap.pause()
    }

    private var currentBlocker: LimitBlocker? {
        if !permission.isGranted { return .permissionMissing }
        // 紧急解除不可用时不限制鼠标，确保用户始终有办法脱离限制。
        if hotKeys.conflicts.contains(.emergencyRelease) { return .emergencyKeyConflict }
        if !settings.limitsAutomatically { return .turnedOff }
        return settings.isPaused ? .paused : nil
    }

    private func updateOverlay(for region: GameRegion?) {
        let isReleased = eventTap.isReleasedByUser
        let hint = isReleased ? nil : menuHint
        guard let region, settings.showsBorder || settings.showsDebugInfo || hint != nil else {
            overlay.hide()
            return
        }
        overlay.show(region, isLimiting: isArmed && !isReleased, hint: hint,
                     debugInfo: settings.showsDebugInfo ? debugInfo(for: region) : nil)
    }

    /// 打开侧栏也不放行时，提示用户如何暂停限制。
    private var menuHint: String? {
        guard settings.alwaysLimits, monitor.isPanelOpen, isArmed || status.blocker == .paused,
              !hotKeys.conflicts.contains(.toggleLimit), let key = hotKeys.shortcuts[.toggleLimit]?.label else { return nil }
        return settings.isPaused ? "已暂停限制，按 \(key) 恢复" : "按 \(key) 暂停限制"
    }

    // MARK: - 诊断信息

    private func debugInfo(for region: GameRegion) -> String {
        let state = status.blocker?.rawValue ?? (eventTap.isReleasedByUser ? "已放行，点击画面内恢复" : "鼠标限制中")
        let pointer = CGEvent(source: nil)?.location ?? .zero
        return """
            \(state) · \(gameState.summary)
            画面 \(region.picture.summary) · 限制 \(region.limit.summary) · 鼠标 \(pointer.x.summary),\(pointer.y.summary) \
            · \(hotKeys.shortcuts[.emergencyRelease]?.label ?? "") 紧急解除
            """
    }

    /// 状态变化时记录一条；限制期间每分钟至少记录一条，用于观察资源占用的变化趋势。
    private func recordState() {
        guard log.isEnabled else { return }
        if let window = monitor.window {
            log.writeIfChanged(window.structure, category: "控件", detail: " · \(window.layout)")
        }
        let region = gameState.region
        log.writeIfChanged("\(gameState.summary) 限制区=\(region?.limit.summary ?? "无") 启用=\(isArmed) 侧栏=\(monitor.isPanelOpen)",
                           category: "状态", detail: " \(eventTap.diagnostics) \(SystemReport.resourceUsage)",
                           interval: region == nil ? .infinity : 60)
    }

    private var settingsSummary: String {
        let ratio = settings.aspectRatio, offsets = settings.edgeOffsets
        let keys = HotKeyCenter.Action.allCases.map {
            (hotKeys.shortcuts[$0]?.label ?? "") + (hotKeys.conflicts.contains($0) ? "(被占用)" : "")
        }
        return [
            "授权=\(permission.isGranted)", "自动限制=\(settings.limitsAutomatically)", "暂停=\(settings.isPaused)",
            "始终限制=\(settings.alwaysLimits)", "悬停=\(settings.menuDwellTime)s",
            "比例=\(ratio.width.summary):\(ratio.height.summary)",
            "微调=\([offsets.top, offsets.bottom, offsets.left, offsets.right].map(\.summary).joined(separator: ","))",
            "边框=\(settings.showsBorder)", "调试=\(settings.showsDebugInfo)", "快捷键=\(keys.joined(separator: ","))"
        ].joined(separator: " ")
    }
}
