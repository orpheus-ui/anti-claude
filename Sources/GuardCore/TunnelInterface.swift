import Foundation
import Darwin

public struct TunnelInterface: Codable, Hashable, Identifiable, Sendable {
    public let name: String
    public let index: UInt32
    public let addresses: [String]
    public var id: String { "\(name):\(index):\(addresses.joined(separator: ","))" }

    public init(name: String, index: UInt32, addresses: [String]) {
        self.name = name
        self.index = index
        self.addresses = addresses.sorted()
    }

    public var isTunnel: Bool { Self.isTunnelName(name) }
    public var hasUsableAddress: Bool { !usableAddresses.isEmpty }

    var usableAddresses: [GuardIPAddress] {
        addresses.compactMap(GuardIPAddress.init(text:)).filter { address in
            guard !address.isLoopback else { return false }
            let bytes = address.bytes
            if bytes.count == 4 {
                return bytes[0] != 0 && !(bytes[0] == 169 && bytes[1] == 254) && bytes[0] < 224
            }
            return bytes.contains(where: { $0 != 0 }) && bytes[0] != 255
                && !(bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80)
        }
    }

    private static func isTunnelName(_ name: String) -> Bool {
        guard name.utf8.count < IFNAMSIZ,
              let prefix = ["utun", "tun", "ppp", "ipsec"].first(where: { name.hasPrefix($0) }) else { return false }
        let unit = name.utf8.dropFirst(prefix.utf8.count)
        return !unit.isEmpty && unit.allSatisfy { (48...57).contains($0) }
    }

    public func isPresent(in interfaces: [TunnelInterface]) -> Bool {
        isTunnel && !addresses.isEmpty && interfaces.contains(self)
    }

    public static func discover() -> [TunnelInterface] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return [] }
        defer { freeifaddrs(first) }
        var result: [String: Set<String>] = [:]
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let item = cursor {
            defer { cursor = item.pointee.ifa_next }
            let info = item.pointee
            let name = String(cString: info.ifa_name)
            guard isTunnelName(name),
                  info.ifa_flags & UInt32(IFF_UP) != 0,
                  let address = info.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET) || address.pointee.sa_family == UInt8(AF_INET6)
            else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count),
                           nil, 0, NI_NUMERICHOST) == 0 {
                result[name, default: []].insert(String(cString: host))
            }
        }
        return result.map { TunnelInterface(name: $0.key, index: if_nametoindex($0.key), addresses: Array($0.value)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
