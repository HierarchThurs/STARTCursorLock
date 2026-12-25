import CoreGraphics
import CursorLockKit
import Testing

@Suite("画面与限制区域")
struct GameRegionTests {
    private let window = CGRect(x: 0, y: 33, width: 1728, height: 1084)
    private let external = CGRect(x: 1728, y: 37, width: 1920, height: 1080)

    @Test("画面在窗口内居中，黑边位于上下或左右")
    func centersPicture() throws {
        let region = try #require(GameRegion(window: window, scale: 2))
        #expect(region.limit == CGRect(x: 0, y: 89, width: 1728, height: 972))
        #expect(region.hasMargin)

        let wide = try #require(GameRegion(window: CGRect(x: -2400, y: -100, width: 2400, height: 1080), scale: 1))
        #expect(wide.limit == CGRect(x: -2160, y: -100, width: 1920, height: 1080))
        #expect(wide.clamp(CGPoint(x: -210, y: -300)) == CGPoint(x: -241, y: -100))
    }

    @Test("画面占满窗口时没有黑边")
    func detectsMissingMargin() throws {
        #expect(try #require(GameRegion(window: external, scale: 2)).hasMargin == false)
        #expect(try #require(GameRegion(window: external, scale: 2, offsets: EdgeOffsets(top: 1))).hasMargin)
    }

    @Test("支持自定义宽高比")
    func appliesAspectRatio() throws {
        let region = try #require(GameRegion(window: window, scale: 2, aspectRatio: AspectRatio(width: 4, height: 3)))
        #expect(abs(region.limit.width - 1084 * 4 / 3) < 0.001)
        #expect(region.limit.height == 1084)
    }

    @Test("四边微调不影响画面，且不超出窗口")
    func appliesOffsets() throws {
        let tuned = try #require(GameRegion(window: window, scale: 2,
                                            offsets: EdgeOffsets(top: 3, bottom: -4, left: 5, right: 6)))
        #expect(tuned.picture == CGRect(x: 0, y: 89, width: 1728, height: 972))
        #expect(tuned.limit == CGRect(x: 5, y: 92, width: 1717, height: 973))

        let widest = try #require(GameRegion(window: window, scale: 2,
                                             offsets: EdgeOffsets(top: -200, bottom: -200, left: -200, right: -200)))
        #expect(widest.limit == window)
        #expect(!widest.hasMargin)
    }

    @Test("区域为空时创建失败")
    func rejectsEmptyRegion() {
        #expect(GameRegion(window: .zero, scale: 1) == nil)
        #expect(GameRegion(window: window, scale: 2, offsets: EdgeOffsets(top: 500, bottom: 500)) == nil)
    }

    @Test("限制后的位置始终在区域内，再次限制不变", arguments: [1, 2] as [CGFloat])
    func clampsInsideRegion(scale: CGFloat) throws {
        for width in stride(from: 951, through: 2500, by: 7) {
            let window = CGRect(x: -width, y: -43, width: width, height: 1101)
            let region = try #require(GameRegion(window: window, scale: scale))
            for x: CGFloat in [-5000, 5000] {
                for y: CGFloat in [-5000, 5000] {
                    let point = region.clamp(CGPoint(x: x, y: y))
                    #expect(region.limit.contains(point) && window.contains(point))
                    #expect(region.clamp(point) == point)
                }
            }
        }
    }

    @Test("识别铺满显示器的窗口，排除切换空间时的偏移")
    func detectsFullScreenWindow() {
        let display = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        #expect(window.fills(display, topInset: 32))
        #expect(display.fills(display, topInset: 0))
        #expect(!window.fills(display, topInset: 0))
        #expect(!window.offsetBy(dx: 20, dy: 0).fills(display, topInset: 32))
        #expect(!CGRect.zero.fills(.zero, topInset: 0))
    }
}
