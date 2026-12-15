import Foundation

/// A development-only ruleset for Anthropic's published core destinations.
/// Generating valid rules is NOT evidence that PF is active or that existing
/// states, anchor precedence, startup, proxies, or auxiliary hosts are covered.
public struct CoreFirewallPolicy: Sendable {
    public enum PolicyError: Error { case invalidTunnel }
    public let rules: String

    /// The privileged installer must independently obtain and verify tunnels.
    /// Never accept a tunnel list or ranges directly from an unprivileged client.
    public init(verifiedTunnels: [TunnelInterface], ranges: ClaudeIPRanges = .bundled) throws {
        guard verifiedTunnels.allSatisfy({ tunnel in
            tunnel.isTunnel && tunnel.index != 0 && tunnel.hasUsableAddress
        }) else { throw PolicyError.invalidTunnel }

        var lines = [
            "# Anti-Claude core destination policy — development only",
            "# No PF activation, anchor installation, or existing-state removal is performed here."
        ]
        for (family, table, isIPv6) in [("inet", "ac_core_v4", false), ("inet6", "ac_core_v6", true)] {
            let cidrs = ranges.networks.filter { $0.isIPv6 == isIPv6 }.map(\.notation).joined(separator: ", ")
            lines.append("table <\(table)> persist { \(cidrs) }")
            for tunnel in Set(verifiedTunnels).sorted(by: { $0.id < $1.id }) {
                let addresses = Set(tunnel.usableAddresses.filter { ($0.bytes.count == 16) == isIPv6 }
                    .compactMap(IPNetwork.literal)).sorted()
                guard !addresses.isEmpty else { continue }
                let local = "{ \(addresses.joined(separator: ", ")) }"
                // Floating PF states could let a formerly tunneled flow bypass
                // later off-tunnel rules. These allows deliberately create none.
                lines.append("pass quick on \(tunnel.name) \(family) from \(local) to <\(table)> no state")
                lines.append("pass quick on \(tunnel.name) \(family) from <\(table)> to \(local) no state")
            }
            lines.append("block drop quick \(family) from any to <\(table)> label \"ac-core-dst-\(isIPv6 ? "v6" : "v4")\"")
            lines.append("block drop quick \(family) from <\(table)> to any label \"ac-core-src-\(isIPv6 ? "v6" : "v4")\"")
        }
        rules = lines.joined(separator: "\n") + "\n"
    }
}
