import Foundation
import CoreAudio

struct AudioDeviceInfo: Identifiable, Equatable, Hashable, Sendable {
    let id: AudioDeviceID
    let uid: String
    let name: String
    let transport: String
    let outputChannels: Int
    let inputChannels: Int
    let sampleRate: Double
    let isVirtual: Bool

    var isLoopbackCapable: Bool {
        inputChannels > 0 && (isVirtual || name.lowercased().contains("blackhole") || name.lowercased().contains("loopback"))
    }

    var idString: String { String(id) }
}

/// CoreAudio 设备枚举（只读，不修改任何系统音频配置）
enum AudioDeviceCatalog {

    static func list() -> [AudioDeviceInfo] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }

        var result: [AudioDeviceInfo] = []
        for id in ids {
            let name = stringProperty(id, kAudioObjectPropertyName)
            let uid = stringProperty(id, kAudioDevicePropertyDeviceUID)
            let transportCode = u32Property(id, kAudioDevicePropertyTransportType)
            let rate = floatProperty(id, kAudioDevicePropertyNominalSampleRate)
            let outs = streamCount(id, kAudioObjectPropertyScopeOutput)
            let ins = streamCount(id, kAudioObjectPropertyScopeInput)
            let transportName = transportDisplay(transportCode)
            let isVirtual = transportCode == kAudioDeviceTransportTypeVirtual || (transportCode == 0x76697274) // 'virt'
            result.append(AudioDeviceInfo(
                id: id, uid: uid, name: name, transport: transportName,
                outputChannels: outs, inputChannels: ins, sampleRate: rate, isVirtual: isVirtual
            ))
        }
        return result
    }

    static func deviceID(forUID uid: String) -> AudioDeviceID? {
        guard !uid.isEmpty else { return nil }
        return list().first(where: { $0.uid == uid })?.id
    }

    static func defaultOutputDeviceID() -> AudioDeviceID? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return status == noErr ? id : nil
    }

    static func defaultOutputDevice() -> AudioDeviceInfo? {
        guard let id = defaultOutputDeviceID() else { return nil }
        return list().first(where: { $0.id == id })
    }

    static func loopbackCandidates() -> [AudioDeviceInfo] {
        list().filter { $0.isLoopbackCapable }
    }

    static func hasBlackHole() -> Bool {
        list().contains { $0.name.lowercased().contains("blackhole") }
    }

    // MARK: - CoreAudio 读取辅助

    private static func stringProperty(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> String {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var cf: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        withUnsafeMutablePointer(to: &cf) { ptr in
            ptr.withMemoryRebound(to: UInt8.self, capacity: Int(size)) { raw in
                _ = AudioObjectGetPropertyData(id, &addr, 0, nil, &size, raw)
            }
        }
        return cf as String
    }

    private static func u32Property(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> UInt32 {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        _ = AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value)
        return value
    }

    private static func floatProperty(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> Double {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var value: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        _ = AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value)
        return value
    }

    private static func streamCount(_ id: AudioDeviceID, _ scope: AudioObjectPropertyScope) -> Int {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr else { return 0 }
        // 每个 AudioStreamID 是一个指针大小的元素
        return Int(size) / MemoryLayout<AudioStreamID>.size
    }

    private static func transportDisplay(_ code: UInt32) -> String {
        switch code {
        case kAudioDeviceTransportTypeBuiltIn: return "内置"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "蓝牙"
        case kAudioDeviceTransportTypeUSB: return "USB"
        case kAudioDeviceTransportTypeVirtual: return "虚拟"
        case kAudioDeviceTransportTypeAggregate: return "聚合"
        case kAudioDeviceTransportTypeAirPlay: return "AirPlay"
        case kAudioDeviceTransportTypeHDMI: return "HDMI"
        case kAudioDeviceTransportTypeDisplayPort: return "DisplayPort"
        case kAudioDeviceTransportTypeThunderbolt: return "Thunderbolt"
        case kAudioDeviceTransportTypePCI: return "PCI"
        default: return "其他(\(fourCC(code)))"
        }
    }

    private static func fourCC(_ v: UInt32) -> String {
        let bytes: [UInt8] = [UInt8((v >> 24) & 0xff), UInt8((v >> 16) & 0xff), UInt8((v >> 8) & 0xff), UInt8(v & 0xff)]
        return String(bytes: bytes, encoding: .ascii) ?? "????"
    }
}