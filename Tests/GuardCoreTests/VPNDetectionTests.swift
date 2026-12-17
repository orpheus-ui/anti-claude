import Testing
import Foundation
@testable import GuardCore

struct VPNDetectionTests {
    private let firstTunnel = TunnelInterface(name: "utun4", index: 18, addresses: ["192.0.2.10", "2001:db8:100::10"])
    private let another = TunnelInterface(name: "utun5", index: 19, addresses: ["10.9.0.2"])

    private func snapshot(_ state: VPNConnectionState = .connected, tunnels: [TunnelInterface]? = nil,
                          available: Bool = true) -> VPNDetectionSnapshot {
        .init(services: [.init(id: "vpn-service", name: "Example VPN", state: state, tunnels: tunnels ?? [firstTunnel])],
              isAvailable: available)
    }

    @Test func connectedServiceProvidesItsNameAndTunnel() {
        #expect(snapshot().providerLabel == "Example VPN")
        #expect(snapshot().trustedTunnels == [firstTunnel])
    }

    @Test func backgroundAdaptersAndAbsentAssociationNeverQualify() {
        #expect(VPNDetectionSnapshot(services: [], isAvailable: true).trustedTunnels.isEmpty)
        #expect(snapshot(tunnels: []).trustedTunnels.isEmpty)
        #expect(snapshot(tunnels: [.init(name: "utun0", index: 10, addresses: ["fe80::1%utun0"])]).trustedTunnels.isEmpty)
    }

    @Test(arguments: [VPNConnectionState.connecting, .disconnecting, .disconnected, .unknown])
    func disconnectedOrTransitioningVPNsNeverGrantAccess(state: VPNConnectionState) {
        #expect(snapshot(state).trustedTunnels.isEmpty)
        #expect(snapshot(state).connectedServices.isEmpty)
    }

    @Test func metadataPermissionFailureDoesNotTrustStaleConnectedServices() {
        #expect(snapshot(available: false).trustedTunnels.isEmpty)
        #expect(snapshot(available: false).connectedServices.isEmpty)
    }

    @Test func automaticallyAcceptsMultipleConnectedProviders() throws {
        let services = [
            VPNService(id: "a", name: "Example VPN", state: .connected, tunnels: [firstTunnel]),
            VPNService(id: "b", name: "Work VPN", state: .connected, tunnels: [another]),
            VPNService(id: "c", name: "Disconnected VPN", state: .disconnected, tunnels: [firstTunnel])
        ]
        let current = VPNDetectionSnapshot(services: services, isAvailable: true)
        #expect(current.trustedTunnels.count == 2)
        #expect(current.providerLabel == "Example VPN, Work VPN")
        let address = try #require(GuardIPAddress(text: "203.0.113.1"))
        var policy = PacketPolicy()
        policy.guardAddress(address)
        for tunnel in current.trustedTunnels {
            #expect(!policy.shouldDrop(source: address, destination: address, interfaceName: tunnel.name,
                                      interfaceIndex: tunnel.index, trustedTunnels: current.trustedTunnels))
        }
        #expect(policy.shouldDrop(source: address, destination: address, interfaceName: "en0",
                                  interfaceIndex: 4, trustedTunnels: current.trustedTunnels))
        #expect(policy.shouldDrop(source: address, destination: address, interfaceName: "utun0",
                                  interfaceIndex: 10, trustedTunnels: current.trustedTunnels))
    }

    @Test func reconnectUsesNewInterfaceAutomaticallyAndRejectsOldOne() throws {
        let reconnected = TunnelInterface(name: "utun8", index: 22, addresses: ["10.0.1.2"])
        let address = try #require(GuardIPAddress(text: "203.0.113.1"))
        var policy = PacketPolicy()
        policy.guardAddress(address)
        let current = snapshot(tunnels: [reconnected]).trustedTunnels
        #expect(!policy.shouldDrop(source: address, destination: address, interfaceName: "utun8",
                                  interfaceIndex: 22, trustedTunnels: current))
        #expect(policy.shouldDrop(source: address, destination: address, interfaceName: firstTunnel.name,
                                 interfaceIndex: firstTunnel.index, trustedTunnels: current))
        #expect(policy.shouldDrop(source: address, destination: address, interfaceName: "utun8",
                                 interfaceIndex: 21, trustedTunnels: current))
    }

    @Test func physicalAndInvalidAdaptersNeverQualify() {
        #expect(snapshot(tunnels: [.init(name: "en0", index: 4, addresses: ["192.168.0.2"])]).trustedTunnels.isEmpty)
        #expect(snapshot(tunnels: [.init(name: "utun4", index: 0, addresses: ["10.8.0.2"])]).trustedTunnels.isEmpty)
    }

    @Test func onlyServiceRootInterfaceIsRead() {
        let interfaces = [firstTunnel, another, TunnelInterface(name: "en0", index: 4, addresses: ["192.168.1.5"])]
        let tunnels = VPNDetector.associatedTunnels(
            ipv4: ["InterfaceName": "utun4", "IncludedRoutes": [["InterfaceName": "utun5"]]],
            ipv6: ["InterfaceName": "en0"], interfaces: interfaces)
        #expect(tunnels == [firstTunnel])
        #expect(VPNDetector.associatedTunnels(ipv4: ["IncludedRoutes": [["InterfaceName": "utun4"]]],
                                              ipv6: nil, interfaces: interfaces).isEmpty)
    }

    @Test func tunnelMetadataMatchesLiveAddressesWhenPresent() {
        let interfaces = [firstTunnel, another]
        #expect(VPNDetector.associatedTunnels(ipv4: ["InterfaceName": "utun4", "Addresses": ["192.0.2.99"]],
                                              ipv6: nil, interfaces: interfaces).isEmpty)
        #expect(VPNDetector.associatedTunnels(ipv4: ["InterfaceName": "utun4", "Addresses": "192.0.2.10"],
                                              ipv6: nil, interfaces: interfaces).isEmpty)
        #expect(VPNDetector.associatedTunnels(ipv4: nil,
            ipv6: ["InterfaceName": "utun4", "Addresses": ["2001:0db8:0100:0:0:0:0:10"]],
            interfaces: interfaces) == [firstTunnel])
        #expect(VPNDetector.associatedTunnels(ipv4: nil, ipv6: ["InterfaceName": "utun5"],
                                              interfaces: interfaces).isEmpty)
    }

    @Test func extendedStatusVerifiesTheTunnelWhenServiceRecordsAreMissing() {
        let interfaces = [firstTunnel, another]
        let extended: [String: Any] = [
            "IPv4": ["InterfaceName": "utun4", "Addresses": ["192.0.2.10"]],
            "IPv6": ["InterfaceName": "utun5"]
        ]
        #expect(VPNDetector.associatedTunnels(ipv4: nil, ipv6: nil, extendedStatus: extended,
                                              interfaces: interfaces) == [firstTunnel])
        let stale = ["IPv4": ["InterfaceName": "utun4", "Addresses": ["192.0.2.99"]]]
        #expect(VPNDetector.associatedTunnels(ipv4: nil, ipv6: nil, extendedStatus: stale,
                                              interfaces: interfaces).isEmpty)
        #expect(VPNDetector.associatedTunnels(ipv4: ["InterfaceName": "utun5"], ipv6: nil,
                                              extendedStatus: extended, interfaces: interfaces) == [another])
    }

    @Test func nativeIPSecTunnelQualifiesWithoutProviderSpecificSettings() {
        let tunnel = TunnelInterface(name: "ipsec0", index: 20, addresses: ["10.9.0.3"])
        let tunnels = VPNDetector.associatedTunnels(ipv4: ["InterfaceName": "ipsec0", "Addresses": ["10.9.0.3"]],
                                                     ipv6: nil, interfaces: [tunnel])
        #expect(snapshot(tunnels: tunnels).trustedTunnels == [tunnel])
    }

    @Test func ordinaryPPPAndEthernetAreNotVPNs() {
        #expect(VPNDetector.isVPN(type: "VPN", subtype: "com.vendor.vpn"))
        #expect(VPNDetector.isVPN(type: "IPSec", subtype: nil))
        #expect(VPNDetector.isVPN(type: "PPP", subtype: "L2TP"))
        #expect(!VPNDetector.isVPN(type: "PPP", subtype: "PPPoE"))
        #expect(!VPNDetector.isVPN(type: "Ethernet", subtype: nil))
    }

    @Test(arguments: ["fe80::1%utun0", "169.254.2.3", "::", "0.0.0.0", "127.0.0.1", "::1", "ff02::1"])
    func nonUsableAddressesDoNotQualify(address: String) {
        #expect(!TunnelInterface(name: "utun0", index: 10, addresses: [address]).hasUsableAddress)
    }

    @Test func oldConfigurationMigratesWithoutTrustingItsRawInterface() throws {
        let legacy = Data(#"{"revision":"old-revision","tunnel":{"name":"utun0","index":10,"addresses":["fe80::1"]}}"#.utf8)
        let config = try JSONDecoder().decode(GuardConfiguration.self, from: legacy)
        #expect(config.policy == "automatic-vpn")
        #expect(config.revision == "old-revision")
        #expect(!(String(data: try JSONEncoder().encode(config), encoding: .utf8) ?? "").contains("utun"))
    }
}

struct ProtectionStateTests {
    private func state(enabled: Bool = true, checking: Bool = false,
                       health: ProviderHealth? = nil, fresh: Bool = true, matches: Bool = true) -> ProtectionState {
        .resolve(isEnabled: enabled, isSettingUp: false, isInitialCheck: checking,
                 health: health, healthIsFresh: fresh, configurationMatches: matches)
    }

    private func health(connected: Bool = true, available: Bool = true) -> ProviderHealth {
        .init(dataReady: true, packetReady: true, tunnelAvailable: connected,
              vpnDetection: .init(services: connected ? [.init(id: "vpn", name: "Example VPN", state: .connected,
                  tunnels: [.init(name: "utun4", index: 18, addresses: ["10.8.0.2"])])] : [], isAvailable: available))
    }

    @Test func packetFirewallLabelRequiresFreshStatusAndAVerifiedTunnel() {
        let status = PacketFirewallStatus(mode: .automatic, phase: .vpnOnly, updatedAt: 20)
        #expect(status.protectionState(hasVerifiedVPN: true, uptime: 21) == .ready)
        #expect(status.protectionState(hasVerifiedVPN: false, uptime: 21) == .checking)
        #expect(status.protectionState(hasVerifiedVPN: true, uptime: 30) == .needsAttention)
    }

    @Test func stoppedPacketFirewallDoesNotRequireAHeartbeat() {
        let stopped = PacketFirewallStatus(mode: .stop, phase: .stopped, updatedAt: 20)
        #expect(stopped.protectionState(hasVerifiedVPN: false, uptime: 200) == .off)
        #expect(stopped.protectionState(hasVerifiedVPN: false, uptime: 10) == .needsAttention)
        let inconsistent = PacketFirewallStatus(mode: .automatic, phase: .stopped, updatedAt: 20)
        #expect(inconsistent.protectionState(hasVerifiedVPN: true, uptime: 21) == .needsAttention)
    }

    @Test func absentHealthTransitionsFromCheckingToAttention() {
        #expect(state(checking: true) == .checking)
        #expect(state(checking: false) == .needsAttention)
    }

    @Test func staleMismatchedOrUnavailableHealthNeverClaimsProtectedOrBlocked() {
        #expect(state(health: health(), fresh: false) == .needsAttention)
        #expect(state(health: health(), matches: false) == .needsAttention)
        #expect(state(health: health(available: false)) == .needsAttention)
        #expect(state(health: .init()) == .needsAttention)
    }

    @Test func verifiedFilterWithoutVPNReportsBlockedAndWithVPNReportsProtected() {
        #expect(state(health: health(connected: false)) == .blocked)
        #expect(state(health: health()) == .ready)
        #expect(state(enabled: false, health: health()) == .off)
    }
}
