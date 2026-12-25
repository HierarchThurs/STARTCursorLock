import AppKit
import CursorLockKit
import SwiftUI

/// 在游戏窗口上显示限制区域的边框、快捷键提示和调试信息。
///
/// 指针下方的窗口即使忽略鼠标，系统仍会向所属应用发送全部移动事件，持续消耗 CPU。
/// 因此四条边各用一个细窄窗口，不覆盖限制区域。
final class RegionOverlay {
    /// 没有上黑边时，提示标签占用的画面顶部高度。
    private static let hintHeight: CGFloat = 44

    private let panels = (0..<4).map { _ in EdgePanel() }

    func hide() { panels.forEach { $0.orderOut(nil) } }

    func show(_ region: GameRegion, isLimiting: Bool, hint: String?, debugInfo: String?) {
        let window = region.window
        let limit = region.limit.offsetBy(dx: -window.minX, dy: -window.minY)
        let topMargin = min(region.picture.minY, region.limit.minY) - window.minY
        let content = RegionOverlayView(windowSize: window.size, limit: limit, topMargin: topMargin, isLimiting: isLimiting)

        let coversPicture = hint != nil && !content.fitsTextInMargin
        let top = CGRect(x: 0, y: 0, width: window.width, height: limit.minY + (coversPicture ? Self.hintHeight : 0))
        let bottom = CGRect(x: limit.minX - 1, y: limit.maxY, width: limit.width + 2, height: 1)
        let left = CGRect(x: limit.minX - 1, y: limit.minY, width: 1, height: limit.height)
        let right = CGRect(x: limit.maxX, y: limit.minY, width: 1, height: limit.height)

        for (panel, edge) in zip(panels, [top, bottom, left, right]) {
            let visible = edge.integral.intersection(CGRect(origin: .zero, size: window.size))
            guard !visible.isEmpty else {
                panel.orderOut(nil)
                continue
            }
            var view = content
            view.origin = visible.origin
            if edge == top {
                view.hint = hint
                view.debugInfo = debugInfo
            }
            panel.show(view, at: visible.offsetBy(dx: window.minX, dy: window.minY))
        }
    }
}

private final class EdgePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    private let hostingView = NSHostingView(rootView: RegionOverlayView())

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        hostingView.sizingOptions = []
        contentView = hostingView
    }

    /// - Parameter rect: 使用 Core Graphics 全局坐标，显示前转换为 AppKit 坐标。
    func show(_ view: RegionOverlayView, at rect: CGRect) {
        guard let mainScreen = NSScreen.screens.first else { return }
        let target = CGRect(x: rect.minX, y: mainScreen.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        if frame != target { setFrame(target, display: false) }
        if hostingView.rootView != view { hostingView.rootView = view }
        if !isVisible { orderFrontRegardless() }
    }
}
