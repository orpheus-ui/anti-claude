import Foundation
import SystemConfiguration

public enum VPNConnectionState: String, Codable, Sendable {
    case connected, connecting, disconnecting, disconnected, unknown

    public var label: String {
        switch self {
        case .connected: return "Connected"
        case .connecting: return "Connecting"
        case .disconnecting: return "Disconnecting"
        case .disconnected: return "Not connected"
        case .unknown: return "Status unavailable"
        }
    }
}

public struct VPNService: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let state: VPNConnectionState
    public let tunnels: [TunnelInterface]

    public init(id: String, name: String, state: VPNConnectionState, tunnels: [TunnelInterface]) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "VPN connection" : name
        self.state = state
        self.tunnels = tunnels
    }
}

public struct VPNDetectionSnapshot: Codable, Equatable, Sendable {
    public let services: [VPNService]
    public let isAvailable: Bool

    public init(services: [VPNService] = [], isAvailable: Bool = false) {
        self.services = services
        self.isAvailable = isAvailable
    }

    /// A virtual adapter alone is never sufficient evidence. It must belong to a
    /// currently connected macOS VPN service and have an actual IP address.
    public var trustedTunnels: [TunnelInterface] {
        guard isAvailable else { return [] }
        return Array(Set(services.filter { $0.state == .connected }.flatMap(\.tunnels)
            .filter { $0.isTunnel && $0.hasUsableAddress && $0.index != 0 }))
            .sorted { $0.name < $1.name }
    }

    public var connectedServices: [VPNService] {
        guard isAvailable else { return [] }
        return services.filter { $0.state == .connected && $0.tunnels.contains(where: trustedTunnels.contains) }
    }

    public var providerLabel: String {
        let names = Array(Set(connectedServices.map(\.name))).sorted()
        return names.isEmpty ? "No VPN connected" : names.joined(separator: ", ")
    }
}

public enum VPNDetector {
    /// Public SystemConfiguration APIs only. No shell commands, traffic probes,
    /// IP-geolocation services, process-name guesses, or undocumented status values.
    public static func capture() -> VPNDetectionSnapshot {
        guard let store = SCDynamicStoreCreate(nil, "AntiClaude VPN detection" as CFString, nil, nil),
              let values = SCDynamicStoreCopyMultiple(store, nil, [
                "Setup:/Network/Service/.*/Interface", "State:/Network/Service/.*/IPv[46]"
              ] as CFArray) as? [String: Any],
              let preferences = SCPreferencesCreate(nil, "AntiClaude VPN detection" as CFString, nil),
              let location = SCNetworkSetCopyCurrent(preferences),
              let systemServices = SCNetworkSetCopyServices(location) as? [SCNetworkService]
        else { return .init() }

        let interfaces = TunnelInterface.discover()
        var services: [VPNService] = []
        for service in systemServices {
            guard SCNetworkServiceGetEnabled(service), let networkInterface = SCNetworkServiceGetInterface(service) else { continue }
            guard let interfaceType = SCNetworkInterfaceGetInterfaceType(networkInterface),
                  let serviceID = SCNetworkServiceGetServiceID(service) else { continue }
            let type = interfaceType as String
            let id = serviceID as String
            let setup = values["Setup:/Network/Service/\(id)/Interface"] as? [String: Any] ?? [:]
            guard isVPN(type: type, subtype: setup["SubType"] as? String) else { continue }
            let name = SCNetworkServiceGetName(service) as String? ?? "VPN connection"
            let connection = SCNetworkConnectionCreateWithServiceID(nil, id as CFString, nil, nil)
            let state = connection.map { mapStatus(SCNetworkConnectionGetStatus($0)) } ?? .unknown
            let ipv4 = values["State:/Network/Service/\(id)/IPv4"] as? [String: Any]
            let ipv6 = values["State:/Network/Service/\(id)/IPv6"] as? [String: Any]
            var extendedStatus: [String: Any]?
            if let connection, state == .connected, ipv4 == nil, ipv6 == nil {
                extendedStatus = SCNetworkConnectionCopyExtendedStatus(connection) as? [String: Any]
            }
            services.append(VPNService(id: id, name: name, state: state,
                                       tunnels: associatedTunnels(ipv4: ipv4, ipv6: ipv6,
                                                                  extendedStatus: extendedStatus, interfaces: interfaces)))
        }
        return .init(services: services.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }, isAvailable: true)
    }

    public static func isVPN(type: String, subtype: String?) -> Bool {
        type == "VPN" || type == "IPSec" || (type == "PPP" && ["L2TP", "PPTP"].contains(subtype ?? ""))
    }

    static func associatedTunnels(ipv4: [String: Any]?, ipv6: [String: Any]?,
                                  extendedStatus: [String: Any]? = nil,
                                  interfaces: [TunnelInterface]) -> [TunnelInterface] {
        // Some packet tunnel providers publish IP configuration only in the
        // connected service's extended status. Require an address match there.
        let useExtendedStatus = ipv4 == nil && ipv6 == nil
        let stateV4 = useExtendedStatus ? extendedStatus?["IPv4"] as? [String: Any] : ipv4
        let stateV6 = useExtendedStatus ? extendedStatus?["IPv6"] as? [String: Any] : ipv6
        return interfaces.filter { tunnel in
            guard tunnel.isTunnel && tunnel.index != 0 else { return false }
            // IncludedRoutes and ExcludedRoutes can refer to physical interfaces.
            return matches(tunnel, state: stateV4, addressSize: 4, requiresAddress: useExtendedStatus)
                || matches(tunnel, state: stateV6, addressSize: 16, requiresAddress: useExtendedStatus)
        }
    }

    private static func matches(_ tunnel: TunnelInterface, state: [String: Any]?, addressSize: Int,
                                requiresAddress: Bool) -> Bool {
        guard let state, state["InterfaceName"] as? String == tunnel.name else { return false }
        let liveAddresses = tunnel.usableAddresses.filter { $0.bytes.count == addressSize }
        // Some services publish only the interface. When they also publish
        // addresses, require a match so stale metadata cannot verify a reused name.
        guard let addresses = state["Addresses"] else { return !requiresAddress && !liveAddresses.isEmpty }
        guard let addresses = addresses as? [String] else { return false }
        return addresses.compactMap(GuardIPAddress.init(text:)).contains(where: liveAddresses.contains)
    }

    private static func mapStatus(_ status: SCNetworkConnectionStatus) -> VPNConnectionState {
        switch status {
        case .connected: return .connected
        case .connecting: return .connecting
        case .disconnecting: return .disconnecting
        case .disconnected: return .disconnected
        default: return .unknown
        }
    }
}

public final class VPNMonitor: @unchecked Sendable {
    private let timer: DispatchSourceTimer

    public init(update: @escaping @Sendable (VPNDetectionSnapshot) -> Void) {
        timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "io.anticlaude.vpn-detection", qos: .utility))
        timer.schedule(deadline: .now(), repeating: .milliseconds(500))
        timer.setEventHandler { update(VPNDetector.capture()) }
        timer.resume()
    }

    deinit { timer.cancel() }
}
