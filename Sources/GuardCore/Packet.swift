import Foundation
import Darwin

public struct GuardIPAddress: Hashable, Sendable {
    public let bytes: [UInt8]
    public var isLoopback: Bool {
        (bytes.count == 4 && bytes[0] == 127)
            || (bytes.count == 16 && bytes.prefix(15).allSatisfy { $0 == 0 } && bytes[15] == 1)
    }
    public init?(text: String) {
        let host = String(text.split(separator: "%", maxSplits: 1).first ?? "")
        var v4 = in_addr()
        if inet_pton(AF_INET, host, &v4) == 1 {
            self.bytes = withUnsafeBytes(of: v4) { Array($0) }; return
        }
        var v6 = in6_addr()
        if inet_pton(AF_INET6, host, &v6) == 1 {
            let raw = withUnsafeBytes(of: v6) { Array($0) }
            self.bytes = Self.normalized(raw); return
        }
        return nil
    }

    private init(raw: [UInt8]) { bytes = Self.normalized(raw) }

    private static func normalized(_ raw: [UInt8]) -> [UInt8] {
        // IPv4-mapped IPv6 and IPv4 packets must refer to the same guarded address.
        if raw.count == 16, raw[0..<10].allSatisfy({ $0 == 0 }), raw[10] == 255, raw[11] == 255 {
            return Array(raw[12..<16])
        }
        return raw
    }

    public static func endpoints(in packet: UnsafeRawBufferPointer) -> (source: GuardIPAddress, destination: GuardIPAddress)? {
        guard let first = packet.first else { return nil }
        switch first >> 4 {
        case 4:
            guard packet.count >= 20 else { return nil }
            let header = Int(first & 15) * 4
            let total = Int(packet[2]) * 256 + Int(packet[3])
            guard header >= 20, header <= packet.count, total >= header, total <= packet.count else { return nil }
            return (GuardIPAddress(raw: Array(packet[12..<16])), GuardIPAddress(raw: Array(packet[16..<20])))
        case 6:
            guard packet.count >= 40 else { return nil }
            let payload = Int(packet[4]) * 256 + Int(packet[5])
            guard payload + 40 <= packet.count else { return nil }
            return (GuardIPAddress(raw: Array(packet[8..<24])), GuardIPAddress(raw: Array(packet[24..<40])))
        default: return nil
        }
    }
}

/// Address rules intentionally survive closed flows. Forgetting an address could release
/// an existing connection after a VPN transition. Shared CDN addresses may overblock.
public struct PacketPolicy: Sendable {
    private var addresses: Set<GuardIPAddress> = []
    private let capacity: Int
    public private(set) var saturated = false
    public var count: Int { addresses.count }

    public init(capacity: Int = 32_768) { self.capacity = capacity }

    public mutating func guardAddress(_ address: GuardIPAddress) {
        guard !addresses.contains(address) else { return }
        guard addresses.count < capacity else { saturated = true; return }
        addresses.insert(address)
    }

    public func shouldDrop(source: GuardIPAddress, destination: GuardIPAddress, interfaceName: String,
                           interfaceIndex: UInt32, trustedTunnels: [TunnelInterface]) -> Bool {
        let coreDestination = ClaudeIPRanges.bundled.networks.contains { $0.contains(source) || $0.contains(destination) }
        guard coreDestination || addresses.contains(source) || addresses.contains(destination) else { return false }
        return !trustedTunnels.contains { tunnel in
            tunnel.isTunnel && tunnel.hasUsableAddress && tunnel.index != 0
                && interfaceName == tunnel.name && interfaceIndex == tunnel.index
        }
    }
}
