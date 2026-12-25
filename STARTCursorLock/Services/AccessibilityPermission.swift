import ApplicationServices
import Combine

/// 辅助功能权限的状态与申请。
final class AccessibilityPermission: ObservableObject {
    @Published private(set) var isGranted = AXIsProcessTrusted()
    var onChange: () -> Void = {}
    private var polling: Task<Void, Never>?

    init() { pollUntilGranted() }

    /// 显示系统的授权提示，并把应用加入系统设置的辅助功能列表。
    func request() {
        // 对应 kAXTrustedCheckOptionPrompt。该全局变量在 Swift 6 中不满足并发安全要求，因此直接使用其值。
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    func refresh() {
        let isGranted = AXIsProcessTrusted()
        guard isGranted != self.isGranted else { return }
        self.isGranted = isGranted
        pollUntilGranted()
        onChange()
    }

    /// 系统没有公开的授权变更通知，因此在未授权期间每秒检查一次。
    private func pollUntilGranted() {
        polling?.cancel()
        guard !isGranted else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.refresh()
            }
        }
    }
}
