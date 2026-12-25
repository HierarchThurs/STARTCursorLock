import CursorLockKit
import SwiftUI

struct LogSettingsView: View {
    let log: RollingLog
    @EnvironmentObject private var settings: AppSettings
    @State private var size = 0
    @State private var exportResult: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $settings.isLoggingEnabled) {
                    Text("记录日志")
                    if settings.isLoggingEnabled && !log.isEnabled {
                        Text("无法写入日志文件。").foregroundStyle(.red)
                    } else {
                        Text("遇到问题时开启，再重现一次问题。关闭后保留已有内容。")
                    }
                }
                LabeledContent {
                    NumberField(title: "最大日志大小", value: $settings.logSizeLimit,
                                range: AppSettings.logSizeLimitRange, unit: "MB", step: 10)
                } label: {
                    Text("最大日志大小")
                    Text("写满后自动丢弃较早的内容。")
                }
                LabeledContent {
                    Button("导出…", action: export).disabled(size == 0)
                } label: {
                    Text("导出日志")
                    Text(exportResult ?? "已记录 \(Int64(size).formatted(.byteCount(style: .file)))")
                }
            } footer: {
                Text("""
                    包含电脑型号、系统和 START 版本、显示器与鼠标参数、同时拦截鼠标的程序名、本应用的设置和运行状态。\
                    不含用户名、键盘输入和游戏画面。日志只保存在本机，不会自动上传。
                    """)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in refresh() }
        .onChange(of: settings.isLoggingEnabled) { _ in refresh() }
    }

    private func refresh() {
        size = log.size
        exportResult = nil
    }

    private func export() {
        guard let window = NSApp.keyWindow else { return }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmm"
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "StartCursorLock-\(formatter.string(from: Date())).txt"
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try log.export(to: url)
                exportResult = "已导出 \(url.lastPathComponent)"
            } catch {
                exportResult = "导出失败：\(error.localizedDescription)"
            }
        }
    }
}
