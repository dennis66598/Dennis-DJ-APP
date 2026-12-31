import Foundation

public struct PowerReport: Sendable, Equatable {
    /// 估算总电流（A）
    public var estimatedAmps: Float = 0
    /// 估算总功率（W）
    public var estimatedWatts: Float = 0
    /// 为满足预算应用的缩放系数（1 = 未触发）
    public var scale: Float = 1
    /// 当前预算（A）
    public var budgetAmps: Float = 0
    /// 是否触发了限流
    public var limited: Bool = false

    public init() {}
}

/// 功率 / 电流保护：按每通道电流上限估算整帧电流，超出电源预算时等比缩放整帧。
/// 目的：避免软件设置（全白、满亮）让 300 像素 WS2815 超过 11.5A 的 GST160A12 额定能力。
public enum PowerLimiter {

    public static func estimateAmps(frame: [RGB], milliampsPerChannel: Float) -> Float {
        var sum: Float = 0
        for c in frame {
            sum += min(max(c.r, 0), 1) + min(max(c.g, 0), 1) + min(max(c.b, 0), 1)
        }
        return sum * milliampsPerChannel / 1000.0
    }

    /// 原地限流，返回报告。
    @discardableResult
    public static func apply(to frame: inout [RGB], config: AppConfig) -> PowerReport {
        var report = PowerReport()
        let budget = config.powerBudgetAmps
        report.budgetAmps = budget
        let amps = estimateAmps(frame: frame, milliampsPerChannel: config.milliampsPerChannel)
        if amps > budget && amps > 0 {
            let k = budget / amps
            for i in frame.indices { frame[i] = frame[i].scaled(k) }
            report.scale = k
            report.limited = true
            report.estimatedAmps = budget
        } else {
            report.scale = 1
            report.limited = false
            report.estimatedAmps = amps
        }
        report.estimatedWatts = report.estimatedAmps * config.psuVoltage
        return report
    }

    /// 满白时理论最大电流（A），用于 UI 提示
    public static func fullWhiteAmps(ledCount: Int, milliampsPerChannel: Float) -> Float {
        Float(ledCount) * 3 * milliampsPerChannel / 1000.0
    }
}