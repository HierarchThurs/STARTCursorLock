import Foundation

/// 有大小上限的本地文本日志。
///
/// 由两个文件组成，各占上限的一半。当前文件写满后替换较早的文件，因此总能保留最近的内容。
public final class RollingLog {
    /// 写在每个文件开头和导出内容开头的说明，轮换后仍可查到运行环境。
    public var header: () -> String = { "" }

    private let directory: URL
    private let current: URL
    private let previous: URL
    private var fileLimit = 0
    private var fileSize = 0
    private var handle: FileHandle?
    private var lastEntries: [String: (text: String, time: TimeInterval)] = [:]
    private let timestamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS Z"
        return formatter
    }()

    public init(directory: URL) {
        self.directory = directory
        current = directory.appendingPathComponent("current.log")
        previous = directory.appendingPathComponent("previous.log")
    }

    /// 文件无法写入时也为 `false`。
    public var isEnabled: Bool { handle != nil }

    /// 已占用的字节数。
    public var size: Int { size(of: current) + size(of: previous) }

    /// 开启或关闭记录，并设置总大小上限（字节）。调小上限会立即裁剪已有内容。
    public func configure(isEnabled: Bool, sizeLimit: Int) {
        let wasEnabled = self.isEnabled
        if fileLimit != sizeLimit / 2 {
            fileLimit = sizeLimit / 2
            close()
            trim(current)
            trim(previous)
            if wasEnabled { open() }
        }
        if isEnabled && !wasEnabled {
            open()
            append("开始记录\n\(header())", category: "日志")
        } else if !isEnabled && wasEnabled {
            append("停止记录", category: "日志")
            close()
        }
    }

    public func write(_ text: String, category: String) {
        guard isEnabled else { return }
        if fileSize >= fileLimit { rotate() }
        append(text, category: category)
    }

    /// 仅在 `text` 与该类别上一条不同，或距上一条超过 `interval` 时写入。`detail` 不参与比较。
    public func writeIfChanged(_ text: String, category: String, detail: @autoclosure () -> String = "",
                               interval: TimeInterval = .infinity) {
        guard isEnabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastEntries[category], last.text == text, now - last.time < interval { return }
        write(text + detail(), category: category)
        lastEntries[category] = (text, now)
    }

    /// 把说明和全部日志合并为一个文件。
    public func export(to url: URL) throws {
        try Data("导出时间 \(timestamp.string(from: Date()))\n\(header())\n\n".utf8).write(to: url)
        let output = try FileHandle(forWritingTo: url)
        defer { try? output.close() }
        try output.seekToEnd()
        for file in [previous, current] where size(of: file) > 0 {
            try output.write(contentsOf: Data(contentsOf: file, options: .mappedIfSafe))
        }
    }

    private func append(_ text: String, category: String) {
        let data = Data("\(timestamp.string(from: Date())) [\(category)] \(text)\n".utf8)
        do {
            try handle?.write(contentsOf: data)
            fileSize += data.count
        } catch {
            close()
        }
    }

    private func rotate() {
        close()
        try? FileManager.default.removeItem(at: previous)
        try? FileManager.default.moveItem(at: current, to: previous)
        open()
        append("接上一个文件\n\(header())", category: "日志")
    }

    private func open() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: current.path) {
            FileManager.default.createFile(atPath: current.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: current)
        fileSize = Int((try? handle?.seekToEnd()) ?? 0)
        lastEntries.removeAll()
    }

    private func close() {
        try? handle?.close()
        handle = nil
    }

    /// 只保留文件末尾，并从完整的一行开始。
    private func trim(_ file: URL) {
        let size = size(of: file)
        guard size > fileLimit, let input = try? FileHandle(forReadingFrom: file) else { return }
        defer { try? input.close() }
        try? input.seek(toOffset: UInt64(size - fileLimit))
        guard let tail = try? input.readToEnd(), let newline = tail.firstIndex(of: UInt8(ascii: "\n")) else { return }
        try? tail[(newline + 1)...].write(to: file, options: .atomic)
    }

    private func size(of file: URL) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
    }
}
