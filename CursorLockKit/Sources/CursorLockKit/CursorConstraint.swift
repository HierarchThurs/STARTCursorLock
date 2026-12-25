import CoreGraphics

/// 逐个判断鼠标事件是否越界，并给出修正后的位置。
///
/// 只做计算，不访问系统状态。时间由调用方以纳秒传入。
public struct CursorConstraint: Sendable {
    /// 累计计数，用于诊断。
    public struct Statistics: Equatable, Sendable {
        public fileprivate(set) var moves = 0
        public fileprivate(set) var drags = 0
        public fileprivate(set) var corrections = 0
        /// 有位移但坐标不变的次数。持续增长说明系统在冻结指针。
        public fileprivate(set) var stalls = 0
    }

    /// 区域的有效时长。主线程停止更新时自动放行，避免鼠标被困住。
    static let regionLifetime: UInt64 = 1_200_000_000

    public private(set) var statistics = Statistics()
    /// 用户是否已按 START 的 Control + Command 组合键解锁。点击画面内后恢复限制。
    public private(set) var isReleasedByUser = false
    public private(set) var isSuspended = false
    private var region: GameRegion?
    private var expiration: UInt64 = 0
    private var lastPoint = CGPoint.zero
    /// 上次定位指针时舍去的小数。
    private var remainder = CGPoint.zero

    public init() {}

    public var isActive: Bool { region != nil && !isSuspended }

    public mutating func setRegion(_ region: GameRegion?, at time: UInt64) {
        self.region = region
        expiration = time + Self.regionLifetime
    }

    /// 清除区域和解锁状态，保留累计计数。
    public mutating func reset(isSuspended: Bool) {
        let statistics = statistics
        self = CursorConstraint()
        self.statistics = statistics
        self.isSuspended = isSuspended
    }

    /// 停止限制，直到下次 `reset(isSuspended:)`。
    public mutating func suspend() { isSuspended = true }

    /// 返回越界事件修正后的位置。事件无需修正时返回 `nil`。
    public mutating func correctedLocation(for type: CGEventType, at point: CGPoint, flags: CGEventFlags,
                                           hasDelta: Bool, time: UInt64) -> CGPoint? {
        guard !isSuspended, let region, time < expiration else { return nil }
        if flags.contains([.maskControl, .maskCommand]) {
            isReleasedByUser = true
            return nil
        }
        if isReleasedByUser {
            if type == .leftMouseDown && region.limit.contains(point) { isReleasedByUser = false }
            return nil
        }
        switch type {
        case .mouseMoved: break
        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged: statistics.drags += 1
        default: return nil
        }
        statistics.moves += 1
        if hasDelta && point == lastPoint { statistics.stalls += 1 }
        lastPoint = point

        // 补回定位时舍去的小数，否则沿边移动时指针会持续向左上漂移。
        let precise = CGPoint(x: point.x + remainder.x, y: point.y + remainder.y)
        guard !region.limit.contains(point) || !region.limit.contains(precise) else { return nil }
        statistics.corrections += 1
        let target = region.clamp(precise)
        let position = Self.pointerPosition(for: target)
        remainder = CGPoint(x: target.x - position.x, y: target.y - position.y)
        return target
    }

    /// 系统定位指针时只接受整数点，向下取整可保证仍在限制区域内。
    public static func pointerPosition(for location: CGPoint) -> CGPoint {
        CGPoint(x: location.x.rounded(.down), y: location.y.rounded(.down))
    }
}
