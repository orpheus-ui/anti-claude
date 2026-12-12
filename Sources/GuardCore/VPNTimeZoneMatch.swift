import Foundation

public struct VPNTimeZoneMatch: Equatable, Sendable {
    public let timeZone: DesktopTimeZone

    public enum MatchError: Error { case invalidResponse }

    public static func useIPv6(for tunnel: TunnelInterface) -> Bool {
        !tunnel.addresses.contains { address in
            GuardIPAddress(text: address)?.bytes.count == 4
                && TunnelInterface(name: tunnel.name, index: tunnel.index, addresses: [address]).hasUsableAddress
        }
    }

    public static func decode(_ data: Data) throws -> VPNTimeZoneMatch {
        struct Response: Decodable {
            let timezone: String?
            let is_bogon: Bool?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.is_bogon != true, let identifier = response.timezone,
              let zone = DesktopTimeZone(identifier: identifier) else { throw MatchError.invalidResponse }
        return VPNTimeZoneMatch(timeZone: zone)
    }

    /// Read only a literal, globally routable answer. The destination hostname
    /// is fixed and HTTPS still verifies its certificate after DNS pinning.
    public static func dnsAddress(_ data: Data, ipv6: Bool) throws -> String {
        struct Response: Decodable {
            struct Answer: Decodable { let type: Int; let data: String }
            let Status: Int
            let Answer: [Answer]?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.Status == 0, let address = response.Answer?.first(where: {
            $0.type == (ipv6 ? 28 : 1) && isPublicAddress($0.data, ipv6: ipv6)
        })?.data else { throw MatchError.invalidResponse }
        return address
    }

    private static func isPublicAddress(_ text: String, ipv6: Bool) -> Bool {
        guard !text.contains("%"), let address = GuardIPAddress(text: text) else { return false }
        let b = address.bytes
        if ipv6 { return b.count == 16 && b[0] & 0xe0 == 0x20 }
        guard b.count == 4 else { return false }
        return b[0] != 0 && b[0] != 10 && b[0] != 127 && b[0] < 224
            && !(b[0] == 169 && b[1] == 254) && !(b[0] == 172 && (16...31).contains(b[1]))
            && !(b[0] == 192 && (b[1] == 168 || (b[1] == 0 && b[2] <= 2)))
            && !(b[0] == 100 && (64...127).contains(b[1]))
            && !(b[0] == 198 && (b[1] == 18 || b[1] == 19 || (b[1] == 51 && b[2] == 100)))
            && !(b[0] == 203 && b[1] == 0 && b[2] == 113)
    }
}
