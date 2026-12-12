import Foundation
import Testing
@testable import GuardCore

struct CoreFirewallPolicyTests {
    @Test func disconnectedPolicyHasNoPassOrDeviceWideBlock() throws {
        let rules = try CoreFirewallPolicy(verifiedTunnels: []).rules
        #expect(!rules.contains("pass "))
        #expect(!rules.contains("block drop all"))
        #expect(rules.contains("2607:6bc0::/48"))
        #expect(rules.contains("153.61.224.0/22"))
        #expect(rules.contains("160.79.104.0/23"))
    }

    @Test(arguments: ["en0", "utun", "utun1\npass quick all", "utun1 all", "ppp-1", "utun1234567890123456"])
    func untrustedInterfaceTextCannotBecomeAnAllowRule(_ name: String) {
        #expect(throws: CoreFirewallPolicy.PolicyError.self) {
            try CoreFirewallPolicy(verifiedTunnels: [.init(name: name, index: 12, addresses: ["10.8.0.2"])])
        }
    }

    @Test func missingInterfaceIndexOrOnlyLinkLocalAddressesCannotAllowTraffic() {
        for tunnel in [TunnelInterface(name: "utun7", index: 0, addresses: ["10.8.0.2"]),
                       TunnelInterface(name: "utun7", index: 12, addresses: ["fe80::1%utun7"])] {
            #expect(throws: CoreFirewallPolicy.PolicyError.self) { try CoreFirewallPolicy(verifiedTunnels: [tunnel]) }
        }
    }

    @Test func macOSParsesDisconnectedSingleAndMultipleTunnelPoliciesWithoutOpeningPF() throws {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let a = TunnelInterface(name: "utun7", index: 12, addresses: ["10.8.0.2"])
        let b = TunnelInterface(name: "ppp0", index: 13, addresses: ["2001:db8::1"])
        for tunnels in [[], [a], [a, b]] {
            let policy = try CoreFirewallPolicy(verifiedTunnels: tunnels)
            let file = temporary.appendingPathComponent("core.pf")
            try policy.rules.write(to: file, atomically: true, encoding: .utf8)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/sbin/pfctl")
            // -n parses only. /dev/null explicitly prevents opening the real PF device.
            process.arguments = ["-n", "-p", "/dev/null", "-f", file.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            #expect(process.terminationStatus == 0)
            for rule in policy.rules.split(separator: "\n") where rule.hasPrefix("pass ") {
                #expect(rule.hasSuffix(" no state"))
            }
        }
    }
}
