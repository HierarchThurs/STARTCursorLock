import CursorLockKit
import SwiftUI

struct RegionSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            Section {
                LabeledContent("画面比例") {
                    HStack(spacing: 6) {
                        NumberField(title: "宽", value: $settings.aspectRatio.width, range: 1...100)
                        Text(":")
                        NumberField(title: "高", value: $settings.aspectRatio.height, range: 1...100)
                    }
                }
            }
            Section {
                offsetRow("上", $settings.edgeOffsets.top)
                offsetRow("下", $settings.edgeOffsets.bottom)
                offsetRow("左", $settings.edgeOffsets.left)
                offsetRow("右", $settings.edgeOffsets.right)
            } header: {
                Text("边界微调")
            } footer: {
                HStack {
                    Text("单位为点。正数向内收，负数向外扩。").foregroundStyle(.secondary)
                    Spacer()
                    Button("恢复默认") {
                        settings.aspectRatio = AspectRatio()
                        settings.edgeOffsets = EdgeOffsets()
                    }
                    .disabled(settings.aspectRatio == AspectRatio() && settings.edgeOffsets == EdgeOffsets())
                }
            }
            Section {
                Toggle("显示限制区域边框", isOn: $settings.showsBorder)
                Toggle(isOn: $settings.showsDebugInfo) {
                    Text("调试模式")
                    Text("显示边框，并在上方黑边中列出窗口、显示器、区域和鼠标坐标。")
                }
            } footer: {
                Text("只在游戏全屏并处于前台时显示。橙色为限制中，青色为已放行。").foregroundStyle(.secondary)
            }
        }
    }

    private func offsetRow(_ title: String, _ value: Binding<CGFloat>) -> some View {
        LabeledContent(title) { NumberField(title: title, value: value, range: -200...200, step: 1) }
    }
}
