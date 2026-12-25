import SwiftUI

/// 按整个游戏窗口排版，只显示从 `origin` 开始、由所在窗口露出的部分。
struct RegionOverlayView: View, Equatable {
    /// 能容纳文字的最小黑边高度。
    private static let minimumTextMargin: CGFloat = 24

    var origin = CGPoint.zero
    var windowSize = CGSize.zero
    var limit = CGRect.zero
    var topMargin: CGFloat = 0
    var isLimiting = false
    var hint: String?
    var debugInfo: String?

    var fitsTextInMargin: Bool { topMargin >= Self.minimumTextMargin }

    var body: some View {
        ZStack(alignment: .topLeading) {
            border
            if fitsTextInMargin {
                marginText
            } else if let hint {
                hintBadge(hint)
            }
        }
        .frame(width: windowSize.width, height: windowSize.height, alignment: .topLeading)
        .offset(x: -origin.x, y: -origin.y)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 线条画在限制区域外侧，不遮挡画面。
    private var border: some View {
        Rectangle()
            .stroke(isLimiting ? Color.orange : Color.cyan, lineWidth: 1)
            .frame(width: limit.width + 1, height: limit.height + 1)
            .offset(x: limit.minX - 0.5, y: limit.minY - 0.5)
    }

    private var marginText: some View {
        VStack(spacing: 2) {
            if let hint { Text(hint).font(.system(size: 13, weight: .semibold)) }
            if let debugInfo {
                Text(debugInfo)
                    .font(.system(size: 12, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: topMargin - 2)
    }

    private func hintBadge(_ hint: String) -> some View {
        Text(hint)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.black.opacity(0.75), in: Capsule())
            .frame(width: limit.width)
            .offset(x: limit.minX, y: limit.minY + 8)
    }
}
