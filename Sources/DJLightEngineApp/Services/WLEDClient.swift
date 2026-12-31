import Foundation
import DJLightEngineCore

enum WLEDError: LocalizedError {
    case invalidHost
    case unreachable(String)
    case badStatus(Int)
    case notWLED

    var errorDescription: String? {
        switch self {
        case .invalidHost: return "WLED 地址为空或格式不正确"
        case .unreachable(let msg): return "无法连接 WLED：\(msg)"
        case .badStatus(let code): return "WLED 返回 HTTP \(code)"
        case .notWLED: return "目标设备返回的不是 WLED 的 JSON 接口"
        }
    }
}

struct WLEDDeviceSnapshot: Equatable, Sendable {
    var name: String = ""
    var firmware: String = ""
    var architecture: String = ""
    var ledCount: Int = 0
    var configLedCount: Int = 0
    var ledTypeID: Int = -1
    var ledTypeName: String = ""
    var gpio: Int = -1
    var maxPowerW: Float = 0
    var ledMilliamps: Float = 0
    var wifiRSSI: Int = 0
    var isLive: Bool = false
    var rgbw: Bool = false

    /// 与任务书目标（WS2815 / GPIO16 / 300 以内）核对
    var ws281xCompatible: Bool {
        // WLED 的 WS281x 类型族（0 = WS2812/WS2811/WS2816 等单线 RGB）
        ledTypeID == 0 || (50...70).contains(ledTypeID)
    }
}

enum WLEDClient {

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 2.5
        config.timeoutIntervalForResource = 4
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    /// 把用户输入整理成干净的 host（去掉 http:// 前缀与路径）
    static func normalizeHost(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        if let range = s.range(of: "http://") { s = String(s[range.upperBound...]) }
        if let range = s.range(of: "https://") { s = String(s[range.upperBound...]) }
        if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
        return s
    }

    static func fetchSnapshot(host: String) async throws -> WLEDDeviceSnapshot {
        let clean = normalizeHost(host)
        guard !clean.isEmpty, clean.rangeOfCharacter(from: .whitespaces) == nil else { throw WLEDError.invalidHost }

        let infoData = try await get(path: "/json/info", host: clean)
        guard let info = try? JSONSerialization.jsonObject(with: infoData) as? [String: Any] else {
            throw WLEDError.notWLED
        }
        guard info["leds"] != nil || info["ver"] != nil else { throw WLEDError.notWLED }

        var snap = WLEDDeviceSnapshot()
        snap.name = info["name"] as? String ?? ""
        snap.firmware = info["ver"] as? String ?? ""
        snap.architecture = info["arch"] as? String ?? ""
        snap.isLive = info["live"] as? Bool ?? false
        if let leds = info["leds"] as? [String: Any], let count = leds["count"] as? Int {
            snap.ledCount = count
        }
        if let wifi = info["wifi"] as? [String: Any], let rssi = wifi["rssi"] as? Int {
            snap.wifiRSSI = rssi
        }

        if let configData = try? await get(path: "/json/config", host: clean),
           let cfg = try? JSONSerialization.jsonObject(with: configData) as? [String: Any],
           let hw = cfg["hw"] as? [String: Any],
           let led = hw["led"] as? [String: Any] {
            if let total = led["total"] as? Int { snap.configLedCount = total }
            if let type = led["type"] as? Int {
                snap.ledTypeID = type
                snap.ledTypeName = ledTypeName(type)
            }
            if let pins = led["pins"] as? [Int], let first = pins.first { snap.gpio = first }
            if let maxpwr = led["maxpwr"] as? Double { snap.maxPowerW = Float(maxpwr) }
            if let ledma = led["ledma"] as? Double { snap.ledMilliamps = Float(ledma) }
            if let rgbw = led["rgbw"] as? Bool { snap.rgbw = rgbw }
            if snap.ledCount == 0, snap.configLedCount > 0 { snap.ledCount = snap.configLedCount }
        }
        return snap
    }

    private static func get(path: String, host: String) async throws -> Data {
        guard let url = URL(string: "http://\(host)\(path)") else { throw WLEDError.invalidHost }
        do {
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw WLEDError.badStatus(http.statusCode)
            }
            return data
        } catch let e as WLEDError {
            throw e
        } catch {
            throw WLEDError.unreachable(error.localizedDescription)
        }
    }

    /// WLED 的 LED 类型 ID → 可读名称（覆盖常见类型，未知则显示原始 ID）
    static func ledTypeName(_ id: Int) -> String {
        switch id {
        case 0: return "WS2812/WS2811/WS2816 系列 (type 0)"
        case 1: return "SK6812 RGBW (type 1)"
        case 2: return "WS2812 RGBW (type 2)"
        case 3: return "WS2812 WWA (type 3)"
        case 4: return "APA102 (type 4)"
        case 5: return "WS2801 (type 5)"
        case 6: return "LPD8806 (type 6)"
        case 7: return "P9813 (type 7)"
        case 8: return "LPD6803 (type 8)"
        case 9: return "SM16825 (type 9)"
        case 10: return "TM1829 (type 10)"
        case 11: return "UCS8904 (type 11)"
        case 12: return "APA106 (type 12)"
        case 13: return "SM16823 (type 13)"
        case 14: return "WS2812 RGBW 备选 (type 14)"
        case 15: return "TM1914 (type 15)"
        case 16: return "GS8608 (type 16)"
        case 50: return "WS2805 (type 50)"
        case 51: return "WS2814 (type 51)"
        case 52: return "WS2814 RGBW (type 52)"
        case 53: return "TM1814 (type 53)"
        case 54: return "TM1914 (type 54)"
        default: return "WLED LED type \(id)"
        }
    }
}