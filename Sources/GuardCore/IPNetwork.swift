import Foundation
import Darwin

public struct IPNetwork: Hashable, Codable, Comparable, Sendable {
    public let address: GuardIPAddress
    public let prefix: Int
    public let notation: String
    public var isIPv6: Bool { address.bytes.count == 16 }

    public init?(_ text: String) {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].contains("%"),
              let address = GuardIPAddress(text: String(parts[0])),
              (address.bytes.count == 16) == parts[0].contains(":"),
              let prefix = Int(parts[1]), String(prefix) == parts[1],
              (0...(address.bytes.count * 8)).contains(prefix) else { return nil }
        for (i, byte) in address.bytes.enumerated() {
            let remaining = max(0, min(8, prefix - i * 8))
            let mask: UInt8 = remaining == 0 ? 0 : UInt8.max << (8 - remaining)
            guard byte & ~mask == 0 else { return nil }
        }
        guard let literal = Self.literal(address) else { return nil }
        self.address = address
        self.prefix = prefix
        notation = "\(literal)/\(prefix)"
    }

    public static func literal(_ address: GuardIPAddress) -> String? {
        var output = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        let result = address.bytes.withUnsafeBytes {
            inet_ntop(address.bytes.count == 4 ? AF_INET : AF_INET6, $0.baseAddress, &output, socklen_t(output.count))
        }
        return result == nil ? nil : String(cString: output)
    }

    public func contains(_ other: GuardIPAddress) -> Bool {
        guard address.bytes.count == other.bytes.count else { return false }
        for (i, byte) in address.bytes.enumerated() {
            let remaining = max(0, min(8, prefix - i * 8))
            let mask: UInt8 = remaining == 0 ? 0 : UInt8.max << (8 - remaining)
            if byte != (other.bytes[i] & mask) { return false }
        }
        return true
    }

    /// Broader or special networks require review instead of unattended acceptance.
    public var isSafePublishedRange: Bool {
        if isIPv6 {
            return prefix >= 32 && address.bytes[0] & 0xe0 == 0x20
                && !IPNetwork("2001:db8::/32")!.contains(address)
        }
        guard prefix >= 16 else { return false }
        return !Self.excludedIPv4.contains { $0.contains(address) || contains($0.address) }
    }

    private static let excludedIPv4 = [
        "0.0.0.0/8", "10.0.0.0/8", "100.64.0.0/10", "127.0.0.0/8", "169.254.0.0/16",
        "172.16.0.0/12", "192.0.0.0/24", "192.0.2.0/24", "192.168.0.0/16", "198.18.0.0/15",
        "198.51.100.0/24", "203.0.113.0/24", "224.0.0.0/4", "240.0.0.0/4"
    ].compactMap(IPNetwork.init)

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.notation < rhs.notation }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        guard let parsed = IPNetwork(value) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid network"))
        }
        self = parsed
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(notation)
    }
}
