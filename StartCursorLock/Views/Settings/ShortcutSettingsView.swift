import SwiftUI

struct ShortcutSettingsView: View {
    @EnvironmentObject private var hotKeys: HotKeyCenter
    @State private var keyMonitor: Any?
    @State private var issue: String?

    var body: some View {
        Form {
            Section {
                ForEach(HotKeyCenter.Action.allCases, id: \.self, content: row)
            } footer: {
                HStack {
                    if let issue {
                        Text(issue).foregroundStyle(.red)
                    } else {
                        Text("点按快捷键后录入新组合，按 Esc 取消。").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("恢复默认") {
                        stopRecording()
                        issue = nil
                        hotKeys.resetToDefaults()
                    }
                    .disabled(hotKeys.shortcuts == HotKeyCenter.defaultShortcuts)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stopRecording() }
        .onDisappear(perform: stopRecording)
    }

    private func row(for action: HotKeyCenter.Action) -> some View {
        let isRecording = hotKeys.recordingAction == action
        return LabeledContent {
            Button(isRecording ? "按下新快捷键" : hotKeys.shortcuts[action]?.label ?? "") {
                isRecording ? stopRecording() : startRecording(action)
            }
            .monospacedDigit()
        } label: {
            Text(action.title)
            if hotKeys.conflicts.contains(action) {
                Text("已被其他应用占用，请重新设置。").foregroundStyle(.red)
            } else if action == .emergencyRelease {
                Text("立即放行鼠标，之后需要手动恢复。")
            }
        }
    }

    /// 只监听本应用设置窗口收到的按键，无需输入监控权限。
    private func startRecording(_ action: HotKeyCenter.Action) {
        stopRecording()
        issue = nil
        hotKeys.recordingAction = action
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let shortcut = Shortcut(event: event)
            stopRecording()
            if !shortcut.isEscape { issue = hotKeys.assign(shortcut, to: action) }
            return nil
        }
    }

    private func stopRecording() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        hotKeys.recordingAction = nil
    }
}
