import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var status: AppStatus
    @EnvironmentObject private var permission: AccessibilityPermission
    @EnvironmentObject private var hotKeys: HotKeyCenter
    @Environment(\.colorScheme) private var colorScheme
    @State private var loginItemStatus = SMAppService.mainApp.status
    @State private var loginItemError: String?
    @State private var hasCheckedPermission = false

    var body: some View {
        Form {
            Section { header }
            Section { permissionRow }
            Section {
                Toggle(isOn: $settings.limitsAutomatically) {
                    Text("自动限制")
                    Text("START 游戏全屏时，自动把鼠标限制在画面内。")
                }
                loginItemRows
                Picker("外观", selection: $settings.appearance) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.title) }
                }
            }
            Section { menuRows }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            loginItemStatus = SMAppService.mainApp.status
            permission.refresh()
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            LogoShape().fill(colorScheme == .dark ? .white : .black).frame(width: 34, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("STARTCursorLock").font(.headline)
                Label(AppStatus.launcherTitle(isRunning: status.isLauncherRunning),
                      systemImage: status.isLauncherRunning ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(status.isLauncherRunning ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                if let blocker = status.blocker { Text(blocker.rawValue).foregroundStyle(.secondary) }
            }
        }
        .padding(.vertical, 4)
    }

    private var permissionRow: some View {
        LabeledContent {
            HStack {
                if permission.isGranted {
                    Label("已授权", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    Button("申请权限…", action: permission.request)
                }
                Button("检测") {
                    permission.refresh()
                    hasCheckedPermission = true
                }
            }
        } label: {
            Text("辅助功能权限")
            Text(permissionDescription)
        }
    }

    private var permissionDescription: String {
        if permission.isGranted { return "用于识别游戏窗口和限制鼠标，不读取画面，不记录键盘。" }
        if hasCheckedPermission { return "未检测到授权。如果系统设置中已经打开，请先移除 STARTCursorLock，再重新申请。" }
        return "申请后，在系统设置中打开 STARTCursorLock 的开关，授权后自动生效。"
    }

    @ViewBuilder private var loginItemRows: some View {
        Toggle(isOn: Binding {
            [.enabled, .requiresApproval].contains(loginItemStatus)
        } set: {
            setLoginItem(isEnabled: $0)
        }) {
            Text("开机自动启动")
            if let loginItemError { Text(loginItemError).foregroundStyle(.red) }
        }
        if loginItemStatus == .requiresApproval {
            LabeledContent("需要在系统设置中允许此登录项") {
                Button("打开系统设置…", action: SMAppService.openSystemSettingsLoginItems)
            }
        }
    }

    @ViewBuilder private var menuRows: some View {
        Picker(selection: $settings.alwaysLimits) {
            Text("自动放行").tag(false)
            Text("始终限制").tag(true)
        } label: {
            Text("打开 START 菜单时")
            if settings.alwaysLimits {
                Text("展开侧栏也不放行，边框上方会提示暂停快捷键 \(hotKeys.shortcuts[.toggleLimit]?.label ?? "")。")
            } else {
                Text("展开侧栏时立即放行鼠标，收起后恢复限制。")
            }
        }
        if !settings.alwaysLimits {
            LabeledContent {
                NumberField(title: "悬停图标多久后放行", value: $settings.menuDwellTime,
                            range: AppSettings.menuDwellTimeRange, unit: "秒", step: 1)
            } label: {
                Text("悬停图标多久后放行")
                Text("鼠标在 START 圆形菜单图标上停够这个时间才放行。只是路过不会放行，中途移开会重新计时。")
            }
        }
    }

    private func setLoginItem(isEnabled: Bool) {
        do {
            try isEnabled ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginItemError = nil
        } catch {
            loginItemError = "设置失败：\(error.localizedDescription)"
        }
        loginItemStatus = SMAppService.mainApp.status
    }
}
