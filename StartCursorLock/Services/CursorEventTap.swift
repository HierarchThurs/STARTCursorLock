import CoreGraphics
import CursorLockKit
import Foundation
import os

/// 在系统分发鼠标事件之前拦截并修正越界的移动。
///
/// 除事件回调外都在主线程使用。回调运行在专用线程上，通过锁与主线程共享 `CursorConstraint`。
final class CursorEventTap {
    enum Interruption: String {
        case timeout = "响应超时"
        case disabledBySystem = "被系统停用"
    }

    private static let eventMask = [
        CGEventType.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .flagsChanged, .leftMouseDown
    ].reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }

    private nonisolated static let callback: CGEventTapCallBack = { _, type, event, context in
        if let context { Unmanaged<CursorEventTap>.fromOpaque(context).takeUnretainedValue().handle(event, type: type) }
        return Unmanaged.passUnretained(event)
    }

    /// 限制期间事件拦截被系统中断时调用，此时已停止限制。
    var onInterruption: (Interruption) -> Void = { _ in }
    private nonisolated let constraint = OSAllocatedUnfairLock(initialState: CursorConstraint())
    private var port: CFMachPort?
    private let eventSource = CGEventSource(stateID: .combinedSessionState)

    init() {
        // 系统默认在每次定位指针后冻结鼠标 0.25 秒，贴边移动时会连续触发。
        eventSource?.localEventsSuppressionInterval = 0
    }

    var isReleasedByUser: Bool { constraint.withLock { $0.isReleasedByUser } }

    var diagnostics: String {
        let statistics = constraint.withLock { $0.statistics }
        let isEnabled = port.map(CGEvent.tapIsEnabled(tap:)) ?? false
        return "拦截=\(isEnabled) 已解锁=\(isReleasedByUser) 移动=\(statistics.moves) 拖动=\(statistics.drags) "
            + "修正=\(statistics.corrections) 冻结=\(statistics.stalls)"
    }

    /// 更新限制区域，为 `nil` 时放行。需要持续调用，长时间未更新会自动放行。
    ///
    /// - Returns: 系统拒绝创建事件拦截时返回 `false`。
    func setRegion(_ region: GameRegion?) -> Bool {
        if region != nil && port == nil && !install() { return false }
        let isActive = constraint.withLock {
            $0.setRegion(region, at: DispatchTime.now().uptimeNanoseconds)
            return $0.isActive
        }
        // 不限制时停用拦截，鼠标事件不再经过本应用。
        if let port, CGEvent.tapIsEnabled(tap: port) != isActive { CGEvent.tapEnable(tap: port, enable: isActive) }
        return true
    }

    func pause() {
        constraint.withLock { $0.reset(isSuspended: true) }
        if let port { CGEvent.tapEnable(tap: port, enable: false) }
    }

    func resume() {
        constraint.withLock { $0.reset(isSuspended: false) }
    }

    /// 移除事件拦截，下次设置区域时重新创建。
    func invalidate() {
        pause()
        if let port { CFMachPortInvalidate(port) }
        port = nil
    }

    private func install() -> Bool {
        // STGame 每次回到前台都会在会话层重新创建自己的拦截，并排在最前。它收到越过窗口边缘的坐标后会
        // 重新定位指针，触发 0.25 秒冻结。HID 层始终先于会话层，可确保它只收到修正后的坐标。
        guard let port = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: Self.eventMask, callback: Self.callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.port = port
        // 使用独立线程，避免主线程繁忙时延迟鼠标事件。端口失效后运行循环随之结束。
        nonisolated(unsafe) let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
            CFRunLoopRun()
        }
        thread.name = "com.hierarch.StartCursorLock.EventTap"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    private nonisolated func handle(_ event: CGEvent, type: CGEventType) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            handleInterruption(type == .tapDisabledByTimeout ? .timeout : .disabledBySystem)
            return
        }
        let location = event.location
        let flags = event.flags
        let hasDelta = event.getIntegerValueField(.mouseEventDeltaX) != 0
            || event.getIntegerValueField(.mouseEventDeltaY) != 0
        let target = constraint.withLock {
            $0.correctedLocation(for: type, at: location, flags: flags, hasDelta: hasDelta,
                                 time: DispatchTime.now().uptimeNanoseconds)
        }
        guard let target else { return }
        // 只修改位置，不改位移量，游戏视角的灵敏度不受影响。
        event.location = target
        CGWarpMouseCursorPosition(CursorConstraint.pointerPosition(for: target))
    }

    private nonisolated func handleInterruption(_ interruption: Interruption) {
        // 主动停用后也可能收到迟到的停用通知，仅在限制期间视为中断。
        let isUnexpected = constraint.withLock {
            guard $0.isActive else { return false }
            $0.suspend()
            return true
        }
        guard isUnexpected else { return }
        Task { @MainActor in onInterruption(interruption) }
    }
}
