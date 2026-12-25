import CoreGraphics
import Foundation

/// 决定操作 START 菜单时是否放行鼠标。
///
/// 侧栏和弹窗立即放行。菜单图标需要持续悬停 `dwellTime` 才放行，此后保持放行直到图标收起，
/// 避免指针仅仅路过图标就解除限制。
public struct MenuReleasePolicy: Sendable {
    /// 打开菜单时也不放行。
    public var alwaysLimits: Bool
    public var dwellTime: TimeInterval
    /// 是否已因悬停图标而放行。
    public private(set) var hasDwelled = false
    private var dwellStart: TimeInterval?

    public init(alwaysLimits: Bool = false, dwellTime: TimeInterval = 3) {
        self.alwaysLimits = alwaysLimits
        self.dwellTime = dwellTime
    }

    public mutating func reset() {
        dwellStart = nil
        hasDwelled = false
    }

    public mutating func shouldRelease(for controls: GameControls, pointer: CGPoint, at time: TimeInterval) -> Bool {
        guard !alwaysLimits, !controls.hasPanel, let icon = controls.expandedMenuIcon else {
            reset()
            return !alwaysLimits && controls.hasPanel
        }
        dwellStart = icon.contains(pointer) ? dwellStart ?? time : nil
        if let dwellStart, time - dwellStart >= dwellTime { hasDwelled = true }
        return hasDwelled
    }

    /// 距离悬停放行的剩余时间。没有在计时时返回 `nil`。
    public func timeUntilRelease(at time: TimeInterval) -> TimeInterval? {
        guard !hasDwelled, let dwellStart else { return nil }
        return dwellTime - (time - dwellStart)
    }
}
