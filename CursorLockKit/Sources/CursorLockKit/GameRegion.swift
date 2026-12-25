import CoreGraphics

/// 游戏画面的宽高比。
public struct AspectRatio: Codable, Equatable, Sendable {
    public var width: CGFloat
    public var height: CGFloat

    public init(width: CGFloat = 16, height: CGFloat = 9) {
        self.width = width
        self.height = height
    }
}

/// 限制区域四边的微调量，单位为点。正数向内收，负数向外扩。
public struct EdgeOffsets: Codable, Equatable, Sendable {
    public var top: CGFloat
    public var bottom: CGFloat
    public var left: CGFloat
    public var right: CGFloat

    public init(top: CGFloat = 0, bottom: CGFloat = 0, left: CGFloat = 0, right: CGFloat = 0) {
        self.top = top
        self.bottom = bottom
        self.left = left
        self.right = right
    }
}

/// 由游戏窗口推算出的画面与限制区域。
///
/// 全部使用 Core Graphics 全局坐标：单位为点，原点在主显示器左上角，y 轴向下。
public struct GameRegion: Equatable, Sendable {
    public let window: CGRect
    /// 窗口内按宽高比居中的游戏画面。
    public let picture: CGRect
    /// 画面经四边微调后的结果，不超出窗口。
    public let limit: CGRect
    /// 所在显示器的像素倍率。
    public let scale: CGFloat

    /// 限制区域不足 1 点时返回 `nil`。
    public init?(window: CGRect, scale: CGFloat, aspectRatio: AspectRatio = .init(), offsets: EdgeOffsets = .init()) {
        let ratio = aspectRatio.width / aspectRatio.height
        let width = min(window.width, window.height * ratio)
        let height = width / ratio
        picture = CGRect(x: window.midX - width / 2, y: window.midY - height / 2, width: width, height: height)

        let left = max(picture.minX + offsets.left, window.minX)
        let top = max(picture.minY + offsets.top, window.minY)
        let right = min(picture.maxX - offsets.right, window.maxX)
        let bottom = min(picture.maxY - offsets.bottom, window.maxY)
        guard right - left >= 1, bottom - top >= 1 else { return nil }
        limit = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        self.window = window
        self.scale = scale
    }

    /// 窗口是否比限制区域至少多出 1 个像素。没有黑边时无需限制。
    public var hasMargin: Bool {
        max(window.width - limit.width, window.height - limit.height) * scale >= 1
    }

    /// 返回限制区域内距离 `point` 最近的像素位置。
    public func clamp(_ point: CGPoint) -> CGPoint {
        // 矩形不包含右、下边缘，因此上界取边缘内侧的最后一个像素。
        func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
            if value < lower { return (lower * scale).rounded(.up) / scale }
            if value >= upper { return ((upper * scale).rounded(.up) - 1) / scale }
            return value
        }
        return CGPoint(x: clamp(point.x, limit.minX, limit.maxX), y: clamp(point.y, limit.minY, limit.maxY))
    }
}

extension CGRect {
    /// 窗口是否已铺满显示器，允许顶部避开高度为 `topInset` 的刘海或菜单栏区域。
    ///
    /// 切换全屏空间的动画期间，窗口已是全屏尺寸但位置仍有偏移，此时返回 `false`。
    public func fills(_ display: CGRect, topInset: CGFloat) -> Bool {
        !isEmpty
            && abs(minX - display.minX) <= 1 && abs(maxX - display.maxX) <= 1 && abs(maxY - display.maxY) <= 1
            && (-1...topInset + 2).contains(minY - display.minY)
    }
}
