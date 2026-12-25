import AppKit

extension NSScreen {
    var displayID: CGDirectDisplayID {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? kCGNullDirectDisplay
    }

    /// 使用 Core Graphics 全局坐标的显示器范围。
    var displayBounds: CGRect { CGDisplayBounds(displayID) }

    /// 全屏窗口顶部可能避开的高度，取刘海与菜单栏中的较大者。
    var topInset: CGFloat { max(safeAreaInsets.top, frame.maxY - visibleFrame.maxY) }

    /// 与 `rect` 重叠面积最大的显示器。
    static func containing(_ rect: CGRect) -> NSScreen? {
        func overlap(_ screen: NSScreen) -> CGFloat {
            let intersection = screen.displayBounds.intersection(rect)
            return intersection.isNull ? 0 : intersection.width * intersection.height
        }
        return screens.max { overlap($0) < overlap($1) }
    }
}
