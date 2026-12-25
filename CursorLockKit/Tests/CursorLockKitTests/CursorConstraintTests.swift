import CoreGraphics
import Testing
@testable import CursorLockKit

@Suite("鼠标限制")
final class CursorConstraintTests {
    private static let movements: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
    private let region = GameRegion(window: CGRect(x: 0, y: 33, width: 1728, height: 1084), scale: 2)!
    private let inside = CGPoint(x: 7, y: 500)
    private let outside = CGPoint(x: 7, y: -5000)
    private var constraint = CursorConstraint()

    init() { constraint.setRegion(region, at: 0) }

    private func move(_ point: CGPoint, _ type: CGEventType = .mouseMoved, flags: CGEventFlags = [],
                               hasDelta: Bool = true, at time: UInt64 = 1) -> CGPoint? {
        constraint.correctedLocation(for: type, at: point, flags: flags, hasDelta: hasDelta, time: time)
    }

    @Test("越界的移动和拖动被限制到最近的边或角", arguments: movements)
    func correctsMovement(type: CGEventType) throws {
        #expect(move(inside, type) == nil)
        #expect(move(outside, type) == CGPoint(x: 7, y: 89))
        for x: CGFloat in [-1e6, 1e6] {
            for y: CGFloat in [-1e6, 1e6] {
                let corrected = try #require(move(CGPoint(x: x, y: y), type))
                #expect(corrected == CGPoint(x: x < 0 ? 0 : 1727.5, y: y < 0 ? 89 : 1060.5))
                #expect(region.limit.contains(corrected))
                #expect(move(CursorConstraint.pointerPosition(for: corrected), type) == nil)
            }
        }
    }

    @Test("点击和滚轮不受影响",
          arguments: [.scrollWheel, .leftMouseDown, .leftMouseUp, .rightMouseDown, .otherMouseDown] as [CGEventType])
    func ignoresOtherEvents(type: CGEventType) {
        #expect(move(outside, type) == nil)
    }

    @Test("沿边移动不漂移，反向移动立即离边",
          arguments: [(89, -1), (1060.5, 1)] as [(CGFloat, CGFloat)], [0.1, 0.3, 5, 40] as [CGFloat])
    func slidesAlongEdge(edge: (position: CGFloat, direction: CGFloat), push: CGFloat) {
        for step: CGFloat in [-0.4, 0.4, -3.3, 3.3] {
            constraint = CursorConstraint()
            constraint.setRegion(region, at: 0)
            // 系统在定位后的整数位置上叠加下一次位移。
            var pointer = CGPoint(x: 864, y: edge.position), location = pointer
            for _ in 0..<200 {
                pointer.x += step
                pointer.y += push * edge.direction
                location = move(pointer) ?? pointer
                #expect(region.limit.contains(location))
                if location != pointer { pointer = CursorConstraint.pointerPosition(for: location) }
            }
            #expect(abs(location.x - (864 + step * 200)) <= 1)

            pointer.y -= 3 * edge.direction
            #expect(abs((move(pointer) ?? pointer).y - (edge.position - 3 * edge.direction)) <= 1)
        }
    }

    @Test("清除区域后放行，重新设置后恢复")
    func followsRegion() {
        constraint.setRegion(nil, at: 1)
        #expect(move(outside, at: 2) == nil && !constraint.isActive)
        constraint.setRegion(region, at: 180_000_000_000)
        #expect(move(outside, at: 180_000_000_001) != nil && constraint.isActive)
    }

    @Test("区域长时间未更新时自动放行")
    func expiresRegion() {
        #expect(move(outside, at: CursorConstraint.regionLifetime - 1) != nil)
        #expect(move(outside, at: CursorConstraint.regionLifetime) == nil)
    }

    @Test("Control + Command 解锁后，点击画面内恢复限制")
    func releasesByUser() {
        #expect(move(inside, .flagsChanged, flags: [.maskCommand, .maskControl]) == nil)
        constraint.setRegion(nil, at: 1)
        constraint.setRegion(region, at: 2)
        #expect(move(outside) == nil)
        #expect(move(outside, .leftMouseDown) == nil && constraint.isReleasedByUser)
        #expect(move(inside, .leftMouseDown) == nil && !constraint.isReleasedByUser)
        #expect(move(outside) != nil)
    }

    @Test("暂停期间不限制，重置后恢复并保留计数")
    func suspends() {
        #expect(move(outside) != nil)
        constraint.suspend()
        constraint.setRegion(region, at: 10)
        #expect(move(outside, at: 11) == nil && !constraint.isActive)
        constraint.reset(isSuspended: false)
        constraint.setRegion(region, at: 20)
        #expect(move(outside, at: 21) != nil)
        #expect(constraint.statistics.corrections == 2)
    }

    @Test("统计移动、拖动和指针冻结")
    func countsEvents() {
        _ = move(inside)
        _ = move(inside)
        _ = move(inside, hasDelta: false)
        _ = move(outside, .leftMouseDragged)
        let statistics = constraint.statistics
        #expect(statistics.moves == 4 && statistics.drags == 1)
        #expect(statistics.corrections == 1 && statistics.stalls == 1)
    }
}
