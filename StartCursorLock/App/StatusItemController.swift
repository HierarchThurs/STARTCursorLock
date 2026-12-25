import AppKit
import Combine

/// 菜单栏图标及其菜单。
final class StatusItemController: NSObject, NSMenuDelegate {
    private let settings: AppSettings
    private let status: AppStatus
    private let permission: AccessibilityPermission
    private let onOpenSettings: () -> Void
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var observation: AnyCancellable?

    init(settings: AppSettings, status: AppStatus, permission: AccessibilityPermission,
         onOpenSettings: @escaping () -> Void) {
        self.settings = settings
        self.status = status
        self.permission = permission
        self.onOpenSettings = onOpenSettings
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.image = .menuBarLogo
        observation = status.$blocker.combineLatest(status.$isLauncherRunning).sink { [weak self] blocker, isRunning in
            let button = self?.statusItem.button
            button?.appearsDisabled = blocker != nil
            button?.toolTip = "StartCursorLock · \(blocker?.rawValue ?? AppStatus.launcherTitle(isRunning: isRunning))"
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        permission.refresh()
        menu.removeAllItems()
        menu.addItem(makeLauncherItem())
        if let blocker = status.blocker { menu.addItem(withTitle: blocker.rawValue, action: nil, keyEquivalent: "") }
        menu.addItem(.separator())
        let automatic = makeItem("自动限制", symbol: "cursorarrow.motionlines", action: #selector(toggleAutomaticLimit))
        automatic.state = settings.limitsAutomatically ? .on : .off
        menu.addItem(automatic)
        if settings.limitsAutomatically {
            menu.addItem(makeItem(settings.isPaused ? "恢复限制" : "暂停限制",
                                  symbol: settings.isPaused ? "play.fill" : "pause.fill", action: #selector(togglePause)))
        }
        menu.addItem(.separator())
        menu.addItem(makeItem("设置…", symbol: "gearshape", action: #selector(openSettings)))
        menu.addItem(.separator())
        menu.addItem(makeItem("退出 StartCursorLock", symbol: "power", action: #selector(quit)))
    }

    private func makeLauncherItem() -> NSMenuItem {
        let title = AppStatus.launcherTitle(isRunning: status.isLauncherRunning)
        guard status.isLauncherRunning else { return makeItem(title, symbol: "circle.dashed", action: nil) }
        let item = makeItem(title, symbol: "checkmark.circle.fill", action: nil)
        // 菜单会把不可点按的项目显示为灰色，富文本标题可以保留颜色。
        item.attributedTitle = NSAttributedString(string: title, attributes: [.foregroundColor: NSColor.systemGreen])
        item.image = item.image?.withSymbolConfiguration(.init(paletteColors: [.white, .systemGreen]))
        return item
    }

    private func makeItem(_ title: String, symbol: String, action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    @objc private func toggleAutomaticLimit() { settings.limitsAutomatically.toggle() }
    @objc private func togglePause() { settings.isPaused.toggle() }
    @objc private func openSettings() { onOpenSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}
