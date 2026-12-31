import Foundation
import AVFoundation
import AudioToolbox
import CoreAudio

enum LoopbackError: LocalizedError {
    case deviceNotFound(String)
    case setDeviceFailed(OSStatus)
    case startFailed(String)

    var errorDescription: String? {
        switch self {
        case .deviceNotFound(let uid): return "找不到回环输入设备（UID: \(uid)）"
        case .setDeviceFailed(let code): return "无法把输入切换到该设备（OSStatus \(code)）"
        case .startFailed(let msg): return "回环输入启动失败：\(msg)"
        }
    }
}

/// 备用采集：通过虚拟声卡（BlackHole 等）的输入设备读取回环音频。
/// 需要用户在 macOS「音频 MIDI 设置」里创建多输出设备，把 Rekordbox 输出同时送到扬声器和 BlackHole。
final class LoopbackCaptureService {

    var onAudio: (([Float], Double) -> Void)?

    private let engine = AVAudioEngine()
    private(set) var isRunning = false
    private(set) var deviceUID: String = ""

    func start(deviceUID: String) throws {
        stop()
        guard let deviceID = AudioDeviceCatalog.deviceID(forUID: deviceUID) else {
            throw LoopbackError.deviceNotFound(deviceUID)
        }

        let input = engine.inputNode
        guard let audioUnit = input.audioUnit else {
            throw LoopbackError.startFailed("无法访问输入音频单元")
        }
        var devID = deviceID
        let status = AudioUnitSetProperty(
            audioUnit,
            kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global,
            0,
            &devID,
            UInt32(MemoryLayout<AudioDeviceID>.size)
        )
        guard status == noErr else { throw LoopbackError.setDeviceFailed(status) }

        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw LoopbackError.startFailed("设备没有可用的输入通道")
        }

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            guard let chData = buffer.floatChannelData else { return }
            let frames = Int(buffer.frameLength)
            let ch = Int(buffer.format.channelCount)
            guard frames > 0, ch > 0 else { return }
            var mono = [Float](repeating: 0, count: frames)
            if ch >= 2 {
                for i in 0..<frames { mono[i] = 0.5 * (chData[0][i] + chData[1][i]) }
            } else {
                for i in 0..<frames { mono[i] = chData[0][i] }
            }
            self.onAudio?(mono, buffer.format.sampleRate)
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw LoopbackError.startFailed(error.localizedDescription)
        }
        isRunning = true
        self.deviceUID = deviceUID
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
    }
}