import ApplicationServices

/// 订阅一个进程的辅助功能通知。不再使用时须调用 `invalidate()`。
final class AccessibilityObserver {
    private let observer: AXObserver
    private let handler: (String) -> Void

    private nonisolated static let callback: AXObserverCallback = { _, _, notification, context in
        guard let context else { return }
        let observer = Unmanaged<AccessibilityObserver>.fromOpaque(context).takeUnretainedValue()
        let name = notification as String
        // 事件源添加在主运行循环上，回调始终位于主线程。
        MainActor.assumeIsolated { observer.handler(name) }
    }

    init?(processID: pid_t, notifications: [String], handler: @escaping (String) -> Void) {
        var observer: AXObserver?
        guard AXObserverCreate(processID, Self.callback, &observer) == .success, let observer else { return nil }
        self.observer = observer
        self.handler = handler
        let application = AXUIElementCreateApplication(processID)
        let context = Unmanaged.passUnretained(self).toOpaque()
        for name in notifications {
            AXObserverAddNotification(observer, application, name as CFString, context)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    func invalidate() {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }
}
