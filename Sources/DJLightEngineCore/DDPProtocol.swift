import Foundation

/// WLED 的 DDP（Distributed Display Protocol）实时数据封装。
///
/// 头部 10 字节：
/// ```
/// byte 0 : flags      0x40 = version 1
/// byte 1 : sequence   1..15 循环
/// byte 2 : data type  0x01 = RGB 8-bit（3 字节/像素）
/// byte 3 : dest ID    1
/// byte 4..7 : offset（字节偏移，大端 32 位）
/// byte 8..9 : length（负载字节数，大端 16 位，最大 1440）
/// ```
/// 负载：R,G,B 顺序，每像素 3 字节。默认 UDP 端口 4048。
public enum DDPProtocol {

    public static let defaultPort: UInt16 = 4048
    public static let headerSize = 10
    public static let maxPayloadBytes = 1440
    public static let pixelsPerPacket = maxPayloadBytes / 3   // 480

    /// 把一帧 RGB 编码为 DDP 报文（300 像素 = 1 包 910 字节；超过 480 像素自动分包）。
    public static func encode(
        frame: [RGB],
        sequence: UInt8 = 1,
        destinationID: UInt8 = 1
    ) -> (packets: [[UInt8]], nextSequence: UInt8) {
        var packets: [[UInt8]] = []
        guard !frame.isEmpty else { return (packets, sequence) }
        var seq = normalizeSequence(sequence)
        var index = 0
        while index < frame.count {
            let count = min(pixelsPerPacket, frame.count - index)
            let payloadLen = count * 3
            var packet = [UInt8](repeating: 0, count: headerSize + payloadLen)
            packet[0] = 0x40
            packet[1] = seq
            packet[2] = 0x01
            packet[3] = destinationID
            let offset = index * 3
            packet[4] = UInt8((offset >> 24) & 0xFF)
            packet[5] = UInt8((offset >> 16) & 0xFF)
            packet[6] = UInt8((offset >> 8) & 0xFF)
            packet[7] = UInt8(offset & 0xFF)
            packet[8] = UInt8((payloadLen >> 8) & 0xFF)
            packet[9] = UInt8(payloadLen & 0xFF)
            var o = headerSize
            for i in index..<(index + count) {
                let c = frame[i].clamped()
                packet[o] = UInt8(min(max(c.r * 255.0 + 0.5, 0), 255))
                packet[o + 1] = UInt8(min(max(c.g * 255.0 + 0.5, 0), 255))
                packet[o + 2] = UInt8(min(max(c.b * 255.0 + 0.5, 0), 255))
                o += 3
            }
            packets.append(packet)
            seq = nextSequenceValue(seq)
            index += count
        }
        return (packets, seq)
    }

    /// 序列号 1..15 循环（0 保留）
    public static func normalizeSequence(_ s: UInt8) -> UInt8 {
        let v = s & 0x0F
        return v == 0 ? 1 : v
    }

    public static func nextSequenceValue(_ s: UInt8) -> UInt8 {
        let v = normalizeSequence(s)
        return v >= 15 ? 1 : v + 1
    }
}