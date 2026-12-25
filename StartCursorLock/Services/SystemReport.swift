import AppKit
import IOKit

/// 写入日志的运行环境，只包含型号、参数和状态。
///
/// 不收集用户名、电脑名、序列号和文件路径。显示器和蓝牙鼠标的名称可能含有真实姓名，同样不收集。
enum SystemReport {
    static var environment: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let launcher = NSWorkspace.shared.urlForApplication(withBundleIdentifier: GameMonitor.launcherBundleID)
            .flatMap(Bundle.init)
        let process = ProcessInfo.processInfo
        return """
            应用 \(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))
            START \(launcher?.infoDictionary?["CFBundleShortVersionString"] ?? "未找到")
            系统 macOS \(process.operatingSystemVersionString)\(process.isLowPowerModeEnabled ? "，低电量模式" : "")
            电脑 \(systemString("hw.model")) · \(systemString("machdep.cpu.brand_string")) \
            · \(process.processorCount) 核 · \(process.physicalMemory >> 30) GB
            显示器 \(displays)
            鼠标 \(pointingDevices)
            其他鼠标拦截程序 \(otherEventTaps)
            """
    }

    /// 累计 CPU 时间和当前内存占用。
    static var resourceUsage: String {
        var usage = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
        }
        guard result == 0 else { return "资源=未知" }
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let ticks = Double(usage.ri_user_time + usage.ri_system_time)
        let seconds = ticks * Double(timebase.numer) / Double(timebase.denom) / 1e9
        return String(format: "CPU=%.2fs 内存=%.1fMB", seconds, Double(usage.ri_phys_footprint) / 1_048_576)
    }

    private static var displays: String {
        NSScreen.screens.map { screen in
            let kind = CGDisplayIsBuiltin(screen.displayID) != 0 ? "内建" : "外接"
            let mirroring = CGDisplayIsInMirrorSet(screen.displayID) != 0 ? " 镜像" : ""
            return "\(kind) \(screen.displayBounds.summary) \(screen.backingScaleFactor.summary)× "
                + "\(screen.maximumFramesPerSecond) Hz 顶部安全区 \(screen.safeAreaInsets.top.summary)\(mirroring)"
        }.joined(separator: "；")
    }

    /// 只读取设备登记信息，不打开设备，无需输入监控权限。
    private static var pointingDevices: String {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iterator) == KERN_SUCCESS
        else { return "未知" }
        defer { IOObjectRelease(iterator) }
        var devices: [String] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            func property<Value>(_ key: String) -> Value? {
                IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? Value
            }
            guard property("PrimaryUsagePage") == kHIDPage_GenericDesktop,
                  property("PrimaryUsage") == kHIDUsage_GD_Mouse else { continue }
            let transport: String = property("Transport") ?? "未知"
            let vendorID: Int = property("VendorID") ?? 0
            let productID: Int = property("ProductID") ?? 0
            let interval: Int = property("ReportInterval") ?? 0
            let rate = interval > 0 ? " \(1_000_000 / interval) Hz" : ""
            devices.append(transport + String(format: " %04X:%04X", vendorID, productID) + rate)
        }
        return devices.isEmpty ? "无" : devices.joined(separator: "；")
    }

    private static var otherEventTaps: String {
        var count: UInt32 = 0
        CGGetEventTapList(0, nil, &count)
        var taps = Array(repeating: CGEventTapInformation(), count: Int(count))
        CGGetEventTapList(count, &taps, &count)
        let mask: CGEventMask = 1 << CGEventType.mouseMoved.rawValue
        let descriptions = taps.prefix(Int(count))
            .filter { $0.eventsOfInterest & mask != 0 && $0.tappingProcess != getpid() }
            .map { tap in
                let access = tap.options == .defaultTap ? "可修改" : "只读"
                return "\(processName(tap.tappingProcess))（\(access)，层 \(tap.tapPoint.rawValue)，\(tap.enabled ? "启用" : "停用")）"
            }
        return descriptions.isEmpty ? "无" : descriptions.joined(separator: "；")
    }

    private static func processName(_ processID: pid_t) -> String {
        var buffer = [UInt8](repeating: 0, count: 256)
        let length = proc_name(processID, &buffer, UInt32(buffer.count))
        return String(decoding: buffer.prefix(Int(max(length, 0))), as: UTF8.self)
    }

    private static func systemString(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0 else { return "未知" }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "未知" }
        return String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
    }
}
