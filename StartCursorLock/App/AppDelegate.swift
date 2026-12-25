import AppKit
import Combine
import CursorLockKit

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let status = AppStatus()
    private let permission = AccessibilityPermission()
    private let hotKeys = HotKeyCenter()
    private let log = RollingLog(directory: .libraryDirectory.appending(path: "Logs/StartCursorLock"))
    private lazy var controller = CursorLockController(settings: settings, status: status, permission: permission,
                                                       hotKeys: hotKeys, log: log)
    private lazy var settingsWindow = SettingsWindowController(settings: settings, status: status,
                                                               permission: permission, hotKeys: hotKeys, log: log)
    private var statusItem: StatusItemController?
    private var appearanceObservation: AnyCancellable?

    static func main() {
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        withExtendedLifetime(delegate) { NSApplication.shared.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        appearanceObservation = settings.$appearance.sink { NSApp.appearance = $0.nsAppearance }
        statusItem = StatusItemController(settings: settings, status: status, permission: permission) { [weak self] in
            self?.settingsWindow.present()
        }
        controller.start()
        if !permission.isGranted || !hotKeys.conflicts.isEmpty { settingsWindow.present() }
    }

    /// 菜单栏图标可能被刘海遮挡，再次打开应用时直接显示设置。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settingsWindow.present()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        log.write("正常退出", category: "应用")
    }

    /// 应用不显示主菜单，仅用它为设置窗口提供关闭和文本编辑快捷键。
    private func makeMainMenu() -> NSMenu {
        let submenu = NSMenu()
        submenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        submenu.addItem(withTitle: "剪切", action: #selector(NSText.cut), keyEquivalent: "x")
        submenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy), keyEquivalent: "c")
        submenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste), keyEquivalent: "v")
        submenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let menu = NSMenu()
        menu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = submenu
        return menu
    }
}
