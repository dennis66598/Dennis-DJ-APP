import Foundation
import DJLightEngineCore
import AppKit
import Darwin

// MARK: - 兼容性测试场景（任务书 4.3 的 A–G）

struct ScenarioDefinition: Identifiable {
    let id: String
    let title: String
    let detail: String
}

struct ScenarioResult: Codable, Equatable {
    var id: String
    var passed: Bool
    var detail: String
    var date: Date
    var peakDB: Float
    var buffersSeen: Bool
}

enum ScenarioCatalog {
    static let all: [ScenarioDefinition] = [
        ScenarioDefinition(id: "A", title: "Mac 内置音频输出", detail: "Rekordbox 音频输出设为 Mac 内置扬声器/内置输出，播放音乐后点击测试。"),
        ScenarioDefinition(id: "B", title: "外接 USB 音频设备", detail: "Rekordbox 输出设为外接 USB 声卡，播放音乐后测试。"),
        ScenarioDefinition(id: "C", title: "DJ 控制器 Master Out", detail: "Rekordbox 主输出设为 DJ 控制器（DDJ/XDJ 等）的 Master 通道，播放后测试。"),
        ScenarioDefinition(id: "D", title: "独立 Cue / Headphone 输出", detail: "Rekordbox 输出设为控制器或声卡的耳机（Cue）通道，播放后测试。"),
        ScenarioDefinition(id: "E", title: "输出设备切换（播放前/播放中）", detail: "在 Rekordbox 里切换音频输出设备后再播放，测试能否正常捕获。"),
        ScenarioDefinition(id: "F", title: "播放中切换输出设备", detail: "音乐播放期间从 A 设备切到 B 设备，测试采集中断检测与自动恢复。"),
        ScenarioDefinition(id: "G", title: "暂停 / 静音 / 重新播放", detail: "播放中暂停、静音、恢复播放，测试状态机进入「暂无声音」并自动恢复。")
    ]
}

// MARK: - 环境诊断报告

struct DiagnosticsReport {
    var generatedAt = Date()
    var lines: [(String, String)] = []
    var text: String = ""
}

enum DiagnosticsCollector {

    static func collect(
        config: AppConfig,
        rekordboxRunning: Bool,
        captureState: CaptureState,
        wledStatus: String,
        scenarioResults: [String: ScenarioResult]
    ) -> DiagnosticsReport {
        var report = DiagnosticsReport()
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var lines: [(String, String)] = []
        func add(_ k: String, _ v: String) { lines.append((k, v)) }

        add("macOS 版本", "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion) (\(ProcessInfo.processInfo.operatingSystemVersionString))")
        add("芯片", sysctlString("machdep.cpu.brand_string") ?? "未知")
        let memGB = Double(ProcessInfo.processInfo.physicalMemory) / 1024 / 1024 / 1024
        add("内存", String(format: "%.0f GB", memGB))
        add("架构", sysctlString("hw.machine") ?? "未知")

        // 工具链
        add("xcode-select 路径", runCommand("/usr/bin/xcode-select", ["-p"]).trimmingCharacters(in: .whitespacesAndNewlines))
        let swiftOut = runCommand("/usr/bin/swift", ["--version"])
        add("Swift 版本", swiftOut.components(separatedBy: .newlines).first ?? "未检测到")
        let xcodeExists = FileManager.default.fileExists(atPath: "/Applications/Xcode.app")
        add("完整 Xcode", xcodeExists ? "已安装" : "未安装（仅 Command Line Tools）")

        // Rekordbox
        let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: config.rekordboxBundleID)
            ?? URL(fileURLWithPath: "/Applications/rekordbox 7/rekordbox.app")
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        let plist = NSDictionary(contentsOf: plistURL) as? [String: Any]
        add("Rekordbox 路径", FileManager.default.fileExists(atPath: appURL.path) ? appURL.path : "未找到")
        add("Rekordbox Bundle ID", plist?["CFBundleIdentifier"] as? String ?? "未读取到")
        add("Rekordbox 版本", plist?["CFBundleShortVersionString"] as? String ?? "未读取到")
        add("Rekordbox 运行状态", rekordboxRunning ? "正在运行" : "未运行")

        // ScreenCaptureKit
        add("ScreenCaptureKit", ScreenCaptureService.isSupported ? "支持（macOS 13+）" : "不支持")
        add("屏幕与系统音频录制权限", ScreenCaptureService.hasPermission() ? "已授权" : "未授权（首次使用会弹窗申请）")
        add("当前采集状态", captureState.title)
        add("采集模式", config.captureMode.displayName)

        // 音频设备
        let devices = AudioDeviceCatalog.list()
        let defaultOut = AudioDeviceCatalog.defaultOutputDevice()
        add("默认输出设备", defaultOut.map { "\($0.name)（\($0.transport)，\(Int($0.sampleRate)) Hz）" } ?? "未知")
        add("BlackHole 虚拟声卡", AudioDeviceCatalog.hasBlackHole() ? "已安装" : "未安装（备用回环方案需要时再安装）")
        var deviceLines: [String] = []
        for d in devices {
            let flags = [d.inputChannels > 0 ? "入\(d.inputChannels)" : nil, d.outputChannels > 0 ? "出\(d.outputChannels)" : nil].compactMap { $0 }.joined(separator: "/")
            deviceLines.append("• \(d.name) [\(d.transport)] \(flags) \(Int(d.sampleRate))Hz uid=\(d.uid)")
        }
        add("音频设备清单（\(devices.count) 个）", "\n" + deviceLines.joined(separator: "\n"))

        // 网络
        let ips = ipv4Interfaces()
        add("局域网 IPv4", ips.isEmpty ? "未检测到 IPv4 接口" : ips.joined(separator: "\n"))
        add("WLED 地址配置", config.wledHost.isEmpty ? "未配置" : "\(config.wledHost):\(config.wledPort)")
        add("WLED 状态", wledStatus)

        // 兼容性测试记录
        var scenarioLines: [String] = []
        for def in ScenarioCatalog.all {
            if let r = scenarioResults[def.id] {
                let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd HH:mm"
                scenarioLines.append("• [\(r.passed ? "通过" : "未通过")] \(def.id). \(def.title)：\(r.detail)（\(df.string(from: r.date))）")
            } else {
                scenarioLines.append("• [未测试] \(def.id). \(def.title)")
            }
        }
        add("音频兼容性测试 A–G", "\n" + scenarioLines.joined(separator: "\n"))

        report.lines = lines

        // Markdown 文本
        var md = "# DJ Light Engine 环境诊断报告\n\n生成时间：\(ISO8601DateFormatter().string(from: report.generatedAt))\n\n"
        for (k, v) in lines {
            if v.hasPrefix("\n") {
                md += "## \(k)\n\(v)\n\n"
            } else {
                md += "- **\(k)**：\(v)\n"
            }
        }
        md += "\n> 说明：报告只包含本机检测结果，未修改任何系统设置或应用安装。\n"
        report.text = md
        return report
    }

    // MARK: - 辅助

    static func runCommand(_ path: String, _ args: [String]) -> String {
        guard FileManager.default.isExecutableFile(atPath: path) else { return "不可用" }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
            p.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return "执行失败：\(error.localizedDescription)"
        }
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }

    static func ipv4Interfaces() -> [String] {
        var result: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(first) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let ifa = p.pointee
            if let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(NI_MAXHOST), nil, 0, NI_NUMERICHOST) == 0 {
                    let name = String(cString: ifa.ifa_name)
                    let ip = String(cString: host)
                    result.append("\(name): \(ip)")
                }
            }
            ptr = ifa.ifa_next
        }
        return result
    }
}

/// 兼容性测试结果持久化
enum ScenarioStore {
    static var fileURL: URL {
        AppPaths.supportDirectory.appendingPathComponent("scenario_results.json")
    }

    static func load() -> [String: ScenarioResult] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([String: ScenarioResult].self, from: data)) ?? [:]
    }

    static func save(_ results: [String: ScenarioResult]) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: AppPaths.supportDirectory, withIntermediateDirectories: true)
        if let data = try? enc.encode(results) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

enum AppPaths {
    /// 配置 / 日志 / 报告目录。默认 `~/Library/Application Support/DJLightEngine`；
    /// 设置环境变量 `DJLE_CONFIG_DIR` 可指向独立目录（用于干净环境测试、便携运行，不会读取旧配置）。
    static var supportDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["DJLE_CONFIG_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("DJLightEngine", isDirectory: true)
    }

    static var configURL: URL { supportDirectory.appendingPathComponent("config.json") }
    static var logURL: URL { supportDirectory.appendingPathComponent("djlightengine.log") }
}