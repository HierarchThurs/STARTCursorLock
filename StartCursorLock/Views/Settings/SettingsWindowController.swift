import AppKit
import CursorLockKit
import SwiftUI

/// 设置窗口，每个标签页是一个 SwiftUI 视图。
final class SettingsWindowController: NSWindowController {
    init(settings: AppSettings, status: AppStatus, permission: AccessibilityPermission,
         hotKeys: HotKeyCenter, log: RollingLog) {
        let tabs = SettingsTabViewController()
        tabs.tabStyle = .toolbar
        tabs.addPage("通用", symbol: "gearshape", GeneralSettingsView()
            .environmentObject(settings).environmentObject(status).environmentObject(permission).environmentObject(hotKeys))
        tabs.addPage("画面区域", symbol: "rectangle.dashed", RegionSettingsView().environmentObject(settings))
        tabs.addPage("快捷键", symbol: "keyboard", ShortcutSettingsView().environmentObject(hotKeys))
        tabs.addPage("日志", symbol: "doc.text", LogSettingsView(log: log).environmentObject(settings))
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(nil)
    }
}

private final class SettingsTabViewController: NSTabViewController {
    func addPage(_ title: String, symbol: String, _ content: some View) {
        let page = NSHostingController(rootView: content
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 460))
        page.title = title
        page.sizingOptions = .preferredContentSize
        let item = NSTabViewItem(viewController: page)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        addTabViewItem(item)
    }

    /// 系统会在切换页面时聚焦第一个输入框，这里取消，由用户点按后再编辑。
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        view.window?.makeFirstResponder(nil)
    }
}
