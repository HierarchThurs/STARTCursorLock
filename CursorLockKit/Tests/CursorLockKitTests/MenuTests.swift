import ApplicationServices
import CursorLockKit
import Foundation
import Testing

/// START 窗口在不同状态下的控件结构。
private enum Fixture {
    static let input = ControlDescriptor(role: kAXTextAreaRole, frame: CGRect(x: 0, y: 1117, width: 0, height: 0))
    static let network = ControlDescriptor(role: kAXGroupRole, childRoles: [kAXImageRole, kAXStaticTextRole],
                                           frame: CGRect(x: 9, y: 109, width: 82.6445, height: 32))
    static let sidebar = ControlDescriptor(role: kAXScrollAreaRole)

    static func icon(_ roles: [String], x: CGFloat) -> ControlDescriptor {
        ControlDescriptor(role: kAXGroupRole, childRoles: roles, frame: CGRect(x: x, y: 90, width: 78, height: 78))
    }

    static let collapsedIcon = icon([kAXImageRole, kAXImageRole, kAXImageRole], x: -55)
    static let hoveredIcon = icon([kAXImageRole, kAXStaticTextRole], x: -33)
    static let leavingIcon = icon([kAXImageRole, kAXImageRole], x: -33)

    static let resting = GameControls([network, collapsedIcon])
    static let hovered = GameControls([network, hoveredIcon])
    static let leaving = GameControls([network, leavingIcon])
    static let opened = GameControls([network, hoveredIcon, sidebar])
}

@Suite("控件识别")
struct GameControlsTests {
    @Test("存在输入区，或同时存在网络状态与菜单图标时，视为游戏画面")
    func recognizesGame() {
        #expect(GameControls([Fixture.input]).isShowingGame)
        #expect(Fixture.resting.isShowingGame)
        #expect(!GameControls([Fixture.network]).isShowingGame)
        #expect(!GameControls([]).isShowingGame)
    }

    @Test("区分菜单图标的收起与展开状态")
    func recognizesMenuIcon() {
        #expect(Fixture.resting.expandedMenuIcon == nil)
        #expect(Fixture.hovered.isShowingGame && Fixture.hovered.expandedMenuIcon != nil)
        #expect(Fixture.leaving.isShowingGame && Fixture.leaving.expandedMenuIcon != nil)
    }

    @Test("未知控件一律视为侧栏或弹窗", arguments: [
        Fixture.sidebar,
        ControlDescriptor(role: ""),
        ControlDescriptor(role: kAXTextAreaRole, frame: CGRect(x: 0, y: 0, width: 200, height: 40)),
        ControlDescriptor(role: kAXGroupRole, childRoles: [kAXStaticTextRole, kAXButtonRole],
                          frame: CGRect(x: 0, y: 0, width: 78, height: 78))
    ])
    func recognizesPanel(control: ControlDescriptor) {
        let controls = GameControls([Fixture.input, Fixture.network, Fixture.collapsedIcon, control])
        #expect(controls.hasPanel && !controls.isShowingGame)
    }
}

@Suite("菜单放行")
final class MenuReleasePolicyTests {
    private var policy = MenuReleasePolicy()

    private func releases(_ controls: GameControls, onIcon: Bool = true, at time: TimeInterval) -> Bool {
        policy.shouldRelease(for: controls, pointer: CGPoint(x: onIcon ? 10 : 400, y: 120), at: time)
    }

    @Test("悬停达到设定时间后放行，直到图标收起")
    func releasesAfterDwelling() {
        #expect(!releases(Fixture.resting, at: 0))
        #expect(policy.timeUntilRelease(at: 0) == nil)
        #expect(!releases(Fixture.hovered, at: 1))
        #expect(policy.timeUntilRelease(at: 1) == 3)
        #expect(!releases(Fixture.hovered, at: 3.9))
        #expect(releases(Fixture.hovered, at: 4))
        #expect(policy.timeUntilRelease(at: 4) == nil)
        #expect(releases(Fixture.leaving, onIcon: false, at: 6))
        #expect(!releases(Fixture.resting, onIcon: false, at: 7))
    }

    @Test("中途移开后重新计时")
    func restartsDwellingAfterLeaving() {
        #expect(!releases(Fixture.hovered, at: 10))
        #expect(!releases(Fixture.leaving, onIcon: false, at: 12))
        #expect(!releases(Fixture.hovered, at: 14))
        #expect(!releases(Fixture.hovered, at: 16.9))
        #expect(releases(Fixture.hovered, at: 17))
    }

    @Test("侧栏立即放行，收起后重新计时")
    func releasesImmediatelyForPanel() {
        policy.dwellTime = 5
        #expect(!releases(Fixture.hovered, at: 0))
        #expect(releases(Fixture.opened, at: 4.9))
        #expect(!releases(Fixture.hovered, at: 5))
    }

    @Test("停留时间为零时悬停即放行")
    func releasesWithoutDwelling() {
        policy.dwellTime = 0
        #expect(releases(Fixture.hovered, at: 0))
    }

    @Test("始终限制时不放行")
    func neverReleasesWhenAlwaysLimiting() {
        policy = MenuReleasePolicy(alwaysLimits: true, dwellTime: 0)
        for controls in [Fixture.resting, Fixture.hovered, Fixture.leaving, Fixture.opened] {
            #expect(!releases(controls, at: 100))
        }
    }
}
