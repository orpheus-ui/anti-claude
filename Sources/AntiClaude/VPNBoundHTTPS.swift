import Foundation
import CBoundHTTPS
#if SWIFT_PACKAGE
import GuardCore
#endif

enum VPNBoundHTTPS {
    enum Endpoint: Sendable {
        case timezone, claudeIPRanges
        var host: String { self == .timezone ? "api.ipapi.is" : "platform.claude.com" }
        var path: String { self == .timezone ? "/" : "/docs/en/api/ip-addresses.md" }
        var accept: String { self == .timezone ? "Accept: application/json" : "Accept: text/markdown" }
    }
    enum RequestError: Error { case tunnelUnavailable, transportUnavailable, rateLimited }

    static func fetch(_ endpoint: Endpoint, tunnel: TunnelInterface) async throws -> Data {
        let task = Task.detached(priority: .utility) {
            try Task.checkCancellation()
            try verify(tunnel)
            let ipv6 = VPNTimeZoneMatch.useIPv6(for: tunnel)
            let dnsHost = ipv6 ? "[2606:4700:4700::1111]" : "1.1.1.1"
            let dns = try get("https://\(dnsHost)/dns-query?name=\(endpoint.host)&type=\(ipv6 ? "AAAA" : "A")",
                              accept: "Accept: application/dns-json", tunnel: tunnel)
            let address = try VPNTimeZoneMatch.dnsAddress(dns, ipv6: ipv6)
            try Task.checkCancellation()
            try verify(tunnel)
            let literal = ipv6 ? "[\(address)]" : address
            let result = try get("https://\(endpoint.host)\(endpoint.path)", accept: endpoint.accept, tunnel: tunnel,
                                 resolve: "\(endpoint.host):443:\(literal)")
            try Task.checkCancellation()
            try verify(tunnel)
            return result
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private static func verify(_ tunnel: TunnelInterface) throws {
        guard VPNDetector.capture().trustedTunnels.contains(tunnel) else { throw RequestError.tunnelUnavailable }
    }

    private static func get(_ url: String, accept: String, tunnel: TunnelInterface, resolve: String? = nil) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: 32 * 1024)
        var used = 0
        var status = 0
        let result = bytes.withUnsafeMutableBufferPointer { buffer in
            let baseAddress = buffer.baseAddress
            let capacity = buffer.count
            let invoke: (UnsafePointer<CChar>?) -> Int32 = { address in
                ac_bound_https_get(url, accept, tunnel.name, tunnel.index, address,
                                   baseAddress, capacity, &used, &status)
            }
            return resolve.map { $0.withCString(invoke) } ?? invoke(nil)
        }
        if status == 429 { throw RequestError.rateLimited }
        guard result == 0, status == 200, used > 0, used <= bytes.count else { throw RequestError.transportUnavailable }
        return Data(bytes.prefix(used))
    }
}
