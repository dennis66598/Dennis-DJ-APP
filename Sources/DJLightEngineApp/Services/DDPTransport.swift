import Foundation
import DJLightEngineCore

/// DDP over UDP 发送器。**必须在单一串行队列上使用**（AppModel 的 renderQueue）。
final class DDPTransport {

    private var fd: Int32 = -1
    private var target = sockaddr_in()
    private var configuredHost = ""
    private var configuredPort: UInt16 = 0
    private var seq: UInt8 = 1

    private(set) var packetsSent: UInt64 = 0
    private(set) var bytesSent: UInt64 = 0
    private(set) var sendErrors: UInt64 = 0
    private(set) var lastError: String?
    private(set) var lastSendTime: CFAbsoluteTime = 0
    private(set) var isConfigured = false

    func configure(host: String, port: UInt16) {
        let clean = WLEDClient.normalizeHost(host)
        if clean == configuredHost && port == configuredPort && (fd >= 0 || clean.isEmpty) { return }
        closeSocket()
        configuredHost = clean
        configuredPort = port
        isConfigured = false
        guard !clean.isEmpty else { return }

        var hints = addrinfo()
        hints.ai_family = AF_INET
        hints.ai_socktype = SOCK_DGRAM
        hints.ai_protocol = IPPROTO_UDP
        var res: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(clean, String(port), &hints, &res)
        guard status == 0, let first = res else {
            lastError = "无法解析主机 \(clean)（getaddrinfo \(status)）"
            return
        }
        defer { freeaddrinfo(res) }
        if let addr = first.pointee.ai_addr {
            memcpy(&target, addr, Int(first.pointee.ai_addrlen))
        }
        let s = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        if s < 0 {
            lastError = String(cString: strerror(errno))
            return
        }
        fd = s
        var bufSize: Int32 = 512 * 1024
        setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &bufSize, socklen_t(MemoryLayout<Int32>.size))
        lastError = nil
        isConfigured = true
    }

    func closeSocket() {
        if fd >= 0 {
            close(fd)
            fd = -1
        }
        isConfigured = false
    }

    /// 编码并发送一帧（300 像素 = 1 个 UDP 包）
    func send(frame: [RGB]) {
        guard fd >= 0, isConfigured else { return }
        let (packets, next) = DDPProtocol.encode(frame: frame, sequence: seq)
        seq = next
        for packet in packets {
            let sent = packet.withUnsafeBytes { (buf: UnsafeRawBufferPointer) -> Int in
                withUnsafePointer(to: &target) { ptr -> Int in
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                        sendto(fd, buf.baseAddress, buf.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
            if sent < 0 {
                sendErrors &+= 1
                lastError = String(cString: strerror(errno))
            } else {
                packetsSent &+= 1
                bytesSent &+= UInt64(sent)
                lastSendTime = CFAbsoluteTimeGetCurrent()
                lastError = nil
            }
        }
    }
}