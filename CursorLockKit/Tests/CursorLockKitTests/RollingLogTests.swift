import CursorLockKit
import Foundation
import Testing

@Suite("日志")
final class RollingLogTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let log: RollingLog

    init() {
        log = RollingLog(directory: directory)
        log.header = { "运行环境" }
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    private func contents(of name: String) throws -> String {
        try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
    }

    @Test("关闭时不创建文件")
    func staysSilentWhenDisabled() {
        log.write("内容", category: "测试")
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test("写满后轮换，总大小不超过上限，且每个文件都有运行环境")
    func rotatesAtSizeLimit() throws {
        log.configure(isEnabled: true, sizeLimit: 20_000)
        for index in 0..<5000 { log.write("第 \(index) 条", category: "测试") }
        #expect((10_000...20_100).contains(log.size))
        #expect(try contents(of: "current.log").hasSuffix("第 4999 条\n"))
        #expect(try contents(of: "current.log").contains("运行环境"))
        #expect(try contents(of: "previous.log").contains("运行环境"))
    }

    @Test("相同内容只写一次，超过间隔后再写")
    func skipsUnchangedText() throws {
        log.configure(isEnabled: true, sizeLimit: 20_000)
        for _ in 0..<10 { log.writeIfChanged("状态", category: "测试", detail: " 附加") }
        #expect(try contents(of: "current.log").components(separatedBy: "状态 附加").count == 2)
        log.writeIfChanged("状态", category: "测试", detail: " 附加", interval: 0)
        #expect(try contents(of: "current.log").components(separatedBy: "状态 附加").count == 3)
    }

    @Test("调小上限时裁剪到完整的一行，并可继续写入")
    func trimsWhenLimitShrinks() throws {
        log.configure(isEnabled: true, sizeLimit: 20_000)
        for index in 0..<300 { log.write("第 \(index) 条", category: "测试") }
        log.configure(isEnabled: true, sizeLimit: 4_000)
        #expect(log.isEnabled && log.size <= 4_000)
        #expect(try contents(of: "current.log").hasPrefix("20"))
        log.write("继续写入", category: "测试")
        #expect(try contents(of: "current.log").hasSuffix("继续写入\n"))
    }

    @Test("导出内容包含运行环境和全部日志，不含关闭后的内容")
    func exportsAllEntries() throws {
        log.configure(isEnabled: true, sizeLimit: 4_000)
        for index in 0..<60 { log.write("第 \(index) 条", category: "测试") }
        log.configure(isEnabled: false, sizeLimit: 4_000)
        log.write("关闭后的内容", category: "测试")
        try log.export(to: directory.appendingPathComponent("export.txt"))
        let exported = try contents(of: "export.txt")
        #expect(exported.hasPrefix("导出时间") && exported.contains("运行环境"))
        #expect(exported.hasSuffix(try contents(of: "previous.log") + contents(of: "current.log")))
        #expect(!exported.contains("关闭后的内容"))
    }
}
