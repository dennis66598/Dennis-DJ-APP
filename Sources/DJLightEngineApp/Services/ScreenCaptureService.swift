import Foundation
import ScreenCaptureKit
import CoreMedia
import CoreGraphics

enum ScreenCaptureError: LocalizedError {
    case noApplication(bundleID: String)
    case noDisplay
    case permissionDenied
    case startFailed(String)

    var errorDescription: String? {
        switch self {
        case .noApplication(let id): return "未在可共享应用列表中找到 \(id)（Rekordbox 可能正在退出）"
        case .noDisplay: return "未找到可用的显示器，无法创建 ScreenCaptureKit 内容过滤器"
        case .permissionDenied: return "屏幕与系统音频录制权限未授权"
        case .startFailed(let msg): return "音频流启动失败：\(msg)"
        }
    }
}

/// ScreenCaptureKit 应用级音频采集。
/// 只捕获指定 Bundle ID 的应用音频（SCContentFilter includingApplications），不使用系统全局音频。
final class ScreenCaptureService: NSObject, SCStreamOutput, SCStreamDelegate {

    /// 音频回调（在内部 audioQueue 上调用）：单声道 PCM Float32 + 采样率
    var onAudio: (([Float], Double) -> Void)?
    /// 流意外停止（主线程回调）
    var onStreamStopped: ((Error?) -> Void)?

    private var stream: SCStream?
    private let audioQueue = DispatchQueue(label: "com.djlightengine.screencapture.audio", qos: .userInteractive)
    private(set) var isRunning = false
    private(set) var receivedBuffers: UInt64 = 0

    static var isSupported: Bool {
        if #available(macOS 13.0, *) { return true } else { return false }
    }

    static func hasPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    @discardableResult
    static func requestPermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func isPermissionError(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == SCStreamErrorDomain && ns.code == -3801 { return true }
        if ns.domain == SCStreamErrorDomain && ns.code == -3803 { return true }
        return false
    }

    static func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// 开始采集指定应用音频。preferredPID：同一 Bundle ID 有多个进程实例时优先锁定这个 PID。
    func start(bundleID: String, preferredPID: pid_t? = nil) async throws {
        await stop()
        guard #available(macOS 13.0, *) else { throw ScreenCaptureError.startFailed("需要 macOS 13 及以上") }

        if !CGPreflightScreenCaptureAccess() {
            // 会触发系统授权弹窗
            _ = CGRequestScreenCaptureAccess()
            throw ScreenCaptureError.permissionDenied
        }

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        } catch {
            if Self.isPermissionError(error) { throw ScreenCaptureError.permissionDenied }
            throw ScreenCaptureError.startFailed(error.localizedDescription)
        }

        let candidates = content.applications.filter { $0.bundleIdentifier == bundleID }
        let app: SCRunningApplication?
        if let pid = preferredPID, let match = candidates.first(where: { $0.processID == pid }) {
            app = match
        } else {
            app = candidates.first
        }
        guard let app else {
            throw ScreenCaptureError.noApplication(bundleID: bundleID)
        }
        guard let display = content.displays.first else {
            throw ScreenCaptureError.noDisplay
        }

        // 只包含 Rekordbox 一个应用的音频/窗口
        let filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])

        let cfg = SCStreamConfiguration()
        cfg.capturesAudio = true
        cfg.excludesCurrentProcessAudio = true
        cfg.sampleRate = 48000
        cfg.channelCount = 2
        cfg.width = 2
        cfg.height = 2
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        cfg.queueDepth = 8
        cfg.showsCursor = false

        let stream = SCStream(filter: filter, configuration: cfg, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: audioQueue)
        do {
            try await stream.startCapture()
        } catch {
            if Self.isPermissionError(error) { throw ScreenCaptureError.permissionDenied }
            throw ScreenCaptureError.startFailed(error.localizedDescription)
        }
        self.stream = stream
        self.isRunning = true
    }

    func stop() async {
        guard let stream else { isRunning = false; return }
        self.stream = nil
        isRunning = false
        try? await stream.stopCapture()
    }

    /// 同步发起停止（不等待完成）
    func stopFireAndForget() {
        guard let stream else { isRunning = false; return }
        self.stream = nil
        isRunning = false
        stream.stopCapture(completionHandler: { _ in })
    }

    // MARK: - SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio else { return }
        guard sampleBuffer.isValid, CMSampleBufferDataIsReady(sampleBuffer) else { return }
        guard let decoded = Self.decode(sampleBuffer: sampleBuffer) else { return }
        receivedBuffers &+= 1
        onAudio?(decoded.samples, decoded.sampleRate)
    }

    // MARK: - SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        self.isRunning = false
        self.stream = nil
        DispatchQueue.main.async { [weak self] in
            self?.onStreamStopped?(error)
        }
    }

    // MARK: - PCM 解码

    /// 把 CMSampleBuffer 解析为单声道 Float32 采样。支持 Float32（planar / interleaved）与 Int16。
    ///
    /// 说明（macOS 27 实测）：ScreenCaptureKit 送来的音频缓冲是 48 kHz / 2ch / Float32 非交错（flags = 0x29）。
    /// 对这种缓冲调用 CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer 会返回
    /// kCMSampleBufferError_ArrayTooSmall（-12737），即使传入的 bufferList 空间远超所需。
    /// 因此这里按 ASBD 预分配 AudioBufferList，再用 CMSampleBuffer.copyPCMData(fromRange:into:) 拷贝 PCM 数据。
    static func decode(sampleBuffer: CMSampleBuffer) -> (samples: [Float], sampleRate: Double)? {
        guard let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPtr = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc) else { return nil }
        let asbd = asbdPtr.pointee
        let numSamples = CMSampleBufferGetNumSamples(sampleBuffer)
        guard numSamples > 0 else { return nil }

        let channels = max(1, Int(asbd.mChannelsPerFrame))
        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        let isNonInterleaved = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
        let bytesPerSample = isFloat ? MemoryLayout<Float>.size : MemoryLayout<Int16>.size
        let frames = Int(numSamples)
        let planeBytes = frames * bytesPerSample
        let totalBytes = planeBytes * channels
        let bufferCount = isNonInterleaved ? channels : 1

        // 数据区 + AudioBufferList 结构区（16 字节对齐）
        let data = UnsafeMutableRawPointer.allocate(byteCount: totalBytes, alignment: 16)
        defer { data.deallocate() }
        let ablRaw = UnsafeMutableRawPointer.allocate(
            byteCount: AudioBufferList.sizeInBytes(maximumBuffers: bufferCount),
            alignment: 16
        )
        defer { ablRaw.deallocate() }
        let abl = UnsafeMutableAudioBufferListPointer(ablRaw.assumingMemoryBound(to: AudioBufferList.self))
        abl.count = bufferCount
        if isNonInterleaved {
            for c in 0..<channels {
                abl[c] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(planeBytes), mData: data + c * planeBytes)
            }
        } else {
            abl[0] = AudioBuffer(mNumberChannels: UInt32(channels), mDataByteSize: UInt32(totalBytes), mData: data)
        }

        do {
            try sampleBuffer.copyPCMData(fromRange: 0..<frames, into: abl.unsafeMutablePointer)
        } catch {
            return nil
        }

        var mono = [Float](repeating: 0, count: frames)
        if isFloat {
            if isNonInterleaved {
                for c in 0..<channels {
                    guard let d = abl[c].mData else { continue }
                    let ptr = d.assumingMemoryBound(to: Float.self)
                    let count = min(frames, Int(abl[c].mDataByteSize) / MemoryLayout<Float>.size)
                    for i in 0..<count { mono[i] += ptr[i] }
                }
                let div = Float(channels)
                for i in 0..<frames { mono[i] /= div }
            } else if let d = abl[0].mData {
                let ptr = d.assumingMemoryBound(to: Float.self)
                let totalFloats = Int(abl[0].mDataByteSize) / MemoryLayout<Float>.size
                let usable = min(frames, totalFloats / channels)
                for i in 0..<usable {
                    var s: Float = 0
                    for c in 0..<channels { s += ptr[i * channels + c] }
                    mono[i] = s / Float(channels)
                }
            }
        } else {
            // Int16 路径（SCK 实际输出 Float32，这里只做兜底）
            if isNonInterleaved {
                for c in 0..<channels {
                    guard let d = abl[c].mData else { continue }
                    let ptr = d.assumingMemoryBound(to: Int16.self)
                    let count = min(frames, Int(abl[c].mDataByteSize) / MemoryLayout<Int16>.size)
                    for i in 0..<count { mono[i] += Float(ptr[i]) / 32768.0 }
                }
                let div = Float(channels)
                for i in 0..<frames { mono[i] /= div }
            } else if let d = abl[0].mData {
                let ptr = d.assumingMemoryBound(to: Int16.self)
                let total = Int(abl[0].mDataByteSize) / MemoryLayout<Int16>.size
                let usable = min(frames, total / channels)
                for i in 0..<usable {
                    var s: Float = 0
                    for c in 0..<channels { s += Float(ptr[i * channels + c]) / 32768.0 }
                    mono[i] = s / Float(channels)
                }
            }
        }
        let rate = asbd.mSampleRate > 0 ? asbd.mSampleRate : 48000
        return (mono, rate)
    }
}
