import CoreGraphics
import Foundation

extension CGFloat {
    /// 最多保留两位小数的文本，用于调试信息和日志。
    var summary: String { String(format: "%g", (self * 100).rounded() / 100) }
}

extension CGRect {
    var summary: String { "\(width.summary)×\(height.summary) @ \(minX.summary),\(minY.summary)" }
}
