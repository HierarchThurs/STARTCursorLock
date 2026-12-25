import AppKit
import SwiftUI

/// 应用标志，上下对称的纸飞机。坐标基于 862 × 1000 的画布。
nonisolated struct LogoShape: Shape {
    private static let canvas = CGSize(width: 862, height: 1000)
    private static let points: [CGPoint] = [
        CGPoint(x: 0, y: 0), CGPoint(x: 862, y: 500), CGPoint(x: 0, y: 1000), CGPoint(x: 284, y: 529),
        CGPoint(x: 284, y: 597), CGPoint(x: 632, y: 500), CGPoint(x: 284, y: 403), CGPoint(x: 284, y: 471)
    ]

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / Self.canvas.width, rect.height / Self.canvas.height)
        let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -Self.canvas.width / 2, y: -Self.canvas.height / 2)
        var path = Path()
        path.addLines(Self.points)
        path.closeSubpath()
        return path.applying(transform)
    }
}

extension NSImage {
    /// 菜单栏图标。使用模板图像，由系统按菜单栏明暗着色。
    static let menuBarLogo: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(LogoShape().path(in: rect.insetBy(dx: 1.5, dy: 1.5)).cgPath)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "StartCursorLock"
        return image
    }()
}
