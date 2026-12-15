import Testing
import Foundation
@testable import GuardCore

struct GuardCoreTests {
    private let policy = GuardPolicy()
    private let tunnel = TunnelInterface(name: "utun7", index: 18, addresses: ["10.8.0.2"])

    @Test func testDomainBoundariesAndCase() {
        for host in ["claude.ai", "API.ANTHROPIC.COM.", "a.b.claude.ai", "claudeusercontent.com", "claude.com"] {
            #expect(GuardPolicy.isClaudeDomain(host))
        }
        for host in ["notclaude.ai", "claude.ai.example.com", "anthropic.company", "example.com", "claude.ai:443"] {
            #expect(!(GuardPolicy.isClaudeDomain(host)))
        }
    }

    @Test func testDesktopAndHelpersAreGuardedWithoutHostnames() {
        for id in ["com.anthropic.claudefordesktop", "com.anthropic.claudefordesktop.helper", "claude"] {
            #expect(policy.scope(of: .init(signingIdentifier: id, hostname: nil)) == .claude)
        }
        #expect(policy.scope(of: .init(signingIdentifier: "org.example.client", hostname: "api.anthropic.com")) == .claude)
    }

    @Test func testUnrelatedBrowsersAndUnattributedFlowsStayOutsideClaudeScope() {
        #expect(policy.scope(of: .init(signingIdentifier: "com.google.Chrome.helper", hostname: "example.com")) == .unrelated)
        #expect(policy.scope(of: .init(signingIdentifier: "com.apple.Safari", hostname: nil)) == .unrelated)
        #expect(policy.scope(of: .init(signingIdentifier: "com.google.chromeevil", hostname: nil)) == .unrelated)
        #expect(policy.scope(of: .init(signingIdentifier: nil, hostname: nil)) == .unrelated)
        #expect(policy.scope(of: .init(signingIdentifier: "", hostname: nil)) == .unrelated)
        #expect(policy.scope(of: .init(signingIdentifier: "com.apple.Safari", hostname: "claude.ai")) == .claude)
    }

    @Test func testNativeClaudeCLIAttribution() {
        let cli = "com.anthropic.claude-code"
        let terminal = "com.apple.Terminal"
        for (app, process) in [(terminal, cli), (cli, terminal), (nil, cli), (cli, nil)] as [(String?, String?)] {
            #expect(policy.scope(of: .init(signingIdentifier: app, hostname: nil,
                                          processSigningIdentifier: process)) == .claude)
        }
        for process in ["org.example.tool", "com.anthropic.claude-code-lookalike"] {
            #expect(policy.scope(of: .init(signingIdentifier: terminal, hostname: nil,
                                          processSigningIdentifier: process)) == .unrelated)
        }
    }

    @Test func testCoreIPv4AndIPv6DestinationsAreGuardedWithoutProcessOrHostname() {
        for address in ["160.79.104.1", "153.61.227.255", "2607:6bc0::1"] {
            #expect(policy.scope(of: .init(signingIdentifier: nil, hostname: nil,
                                          remoteAddress: GuardIPAddress(text: address))) == .claude)
        }
    }

    @Test func testOnlyVerifiedVPNTunnelsCanPassGuardedPackets() throws {
        let remote = try #require(GuardIPAddress(text: "203.0.113.1"))
        let local = try #require(GuardIPAddress(text: "10.8.0.2"))
        var packets = PacketPolicy()
        packets.guardAddress(remote)
        func drop(_ name: String, _ index: UInt32, _ present: Bool = true, reverse: Bool = false) -> Bool {
            packets.shouldDrop(source: reverse ? remote : local, destination: reverse ? local : remote,
                               interfaceName: name, interfaceIndex: index, trustedTunnels: present ? [tunnel] : [])
        }
        #expect(!(drop("utun7", 18)))
        #expect(!(drop("utun7", 18, reverse: true)))
        #expect(drop("en0", 18))
        #expect(drop("utun8", 18))
        #expect(drop("utun7", 19))
        #expect(drop("utun7", 18, false))
        #expect(drop("en0", 4, reverse: true))
        #expect(packets.shouldDrop(source: local, destination: remote, interfaceName: "utun7",
                                        interfaceIndex: 18, trustedTunnels: []))
    }

    @Test func testUnrelatedAddressesAreUnaffected() throws {
        let a = try #require(GuardIPAddress(text: "192.0.2.1"))
        let b = try #require(GuardIPAddress(text: "192.0.2.2"))
        #expect(!(PacketPolicy().shouldDrop(source: a, destination: b, interfaceName: "en0",
                                                 interfaceIndex: 4, trustedTunnels: [])))
    }

    @Test func testAddressExhaustionFailsClosedInsteadOfEvictingRules() throws {
        var packets = PacketPolicy(capacity: 1)
        let a = try #require(GuardIPAddress(text: "192.0.2.1"))
        let b = try #require(GuardIPAddress(text: "192.0.2.2"))
        packets.guardAddress(a)
        packets.guardAddress(a)
        #expect(!(packets.saturated))
        packets.guardAddress(b)
        #expect(packets.saturated)
        #expect(packets.count == 1)
        // The data provider rejects new guarded flows when registration saturates.
        // Retain existing packet rules without blocking every unrelated destination.
        #expect(packets.shouldDrop(source: a, destination: b, interfaceName: "en0", interfaceIndex: 4,
                                  trustedTunnels: []))
        #expect(!packets.shouldDrop(source: b, destination: b, interfaceName: "en0", interfaceIndex: 4,
                                   trustedTunnels: []))
    }

    @Test func testBundledCoreRangesBlockBeforeAnyFlowHasBeenLearned() throws {
        let local = try #require(GuardIPAddress(text: "192.0.2.2"))
        for literal in ["160.79.105.255", "153.61.224.0", "2607:6bc0::1"] {
            let remote = try #require(GuardIPAddress(text: literal))
            let packets = PacketPolicy()
            #expect(packets.shouldDrop(source: local, destination: remote, interfaceName: "en0",
                                       interfaceIndex: 4, trustedTunnels: [tunnel]))
            #expect(packets.shouldDrop(source: remote, destination: local, interfaceName: "en0",
                                       interfaceIndex: 4, trustedTunnels: []))
            #expect(!packets.shouldDrop(source: local, destination: remote, interfaceName: tunnel.name,
                                        interfaceIndex: tunnel.index, trustedTunnels: [tunnel]))
        }
    }



    @Test func testIPv4AndIPv6PacketParsing() throws {
        var v4 = [UInt8](repeating: 0, count: 20)
        v4[0] = 0x45; v4[3] = 20
        v4.replaceSubrange(12..<16, with: [192, 0, 2, 1])
        v4.replaceSubrange(16..<20, with: [203, 0, 113, 2])
        let endpoints = try #require(v4.withUnsafeBytes { GuardIPAddress.endpoints(in: $0) })
        #expect(endpoints.source == GuardIPAddress(text: "192.0.2.1"))
        #expect(endpoints.destination == GuardIPAddress(text: "203.0.113.2"))
        var v6 = [UInt8](repeating: 0, count: 40)
        v6[0] = 0x60
        v6.replaceSubrange(8..<24, with: try #require(GuardIPAddress(text: "2001:db8::1")).bytes)
        v6.replaceSubrange(24..<40, with: try #require(GuardIPAddress(text: "2001:db8::2")).bytes)
        let endpoints6 = try #require(v6.withUnsafeBytes { GuardIPAddress.endpoints(in: $0) })
        #expect(endpoints6.destination == GuardIPAddress(text: "2001:db8::2"))
    }

    @Test func testMalformedPacketsAreRejectedWithoutReadingPastBuffer() {
        for count in 0..<40 {
            let bytes = [UInt8](repeating: 0x60, count: count)
            #expect(bytes.withUnsafeBytes { GuardIPAddress.endpoints(in: $0) } == nil)
        }
        var malformed = [UInt8](repeating: 0, count: 20)
        malformed[0] = 0x4f; malformed[3] = 20
        #expect(malformed.withUnsafeBytes { GuardIPAddress.endpoints(in: $0) } == nil)
        malformed[0] = 0x45; malformed[3] = 255
        #expect(malformed.withUnsafeBytes { GuardIPAddress.endpoints(in: $0) } == nil)
    }

    @Test func testMappedIPv6CannotBypassIPv4Rule() {
        #expect(GuardIPAddress(text: "::ffff:192.0.2.1") == GuardIPAddress(text: "192.0.2.1"))
        #expect(GuardIPAddress(text: "claude.ai") == nil)
    }

    @Test func testMissingOrMalformedConfigurationUsesAutomaticDetection() {
        #expect(GuardConfiguration.decode(nil).policy == "automatic-vpn")
        #expect(GuardConfiguration.decode(["configuration": Data("oops".utf8)]).policy == "automatic-vpn")
        let config = GuardConfiguration()
        #expect(GuardConfiguration.decode(config.vendorDictionary) == config)
    }

    @Test func testHealthRequiresBothProvidersAndTunnel() {
        #expect(!(ProviderHealth().ready))
        #expect(!(ProviderHealth(dataReady: true, packetReady: false, tunnelAvailable: true).ready))
        #expect(!(ProviderHealth(dataReady: true, packetReady: true, tunnelAvailable: false).ready))
        #expect(!(ProviderHealth(dataReady: true, packetReady: true, tunnelAvailable: true, saturated: true).ready))
        #expect(!ProviderHealth(dataReady: true, packetReady: true, tunnelAvailable: true).ready)
        let vpn = VPNDetectionSnapshot(services: [.init(id: "vpn", name: "VPN", state: .connected, tunnels: [tunnel])], isAvailable: true)
        #expect(ProviderHealth(dataReady: true, packetReady: true, tunnelAvailable: true, vpnDetection: vpn).ready)
    }
}
