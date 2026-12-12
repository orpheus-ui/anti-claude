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
                "Setup:/Network/Service/.*", "State:/Network/Service/.*/IPv[46]"
              ] as CFArray) as? [String: Any],
              let preferences = SCPreferencesCreate(nil, "AntiClaude VPN detection" as CFString, nil),
              let systemServices = SCNetworkServiceCopyAll(preferences) as? [SCNetworkService]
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
            let names = associatedInterfaces(ipv4: ipv4, ipv6: ipv6)
            services.append(VPNService(id: id, name: name, state: state,
                                       tunnels: interfaces.filter { names.contains($0.name) }))
        }
        return .init(services: services.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }, isAvailable: true)
    }

    public static func isVPN(type: String, subtype: String?) -> Bool {
        type == "VPN" || type == "IPSec" || (type == "PPP" && ["L2TP", "PPTP"].contains(subtype ?? ""))
    }

    public static func associatedInterfaces(ipv4: [String: Any]?, ipv6: [String: Any]?) -> Set<String> {
        // Read the service's root interface only. IncludedRoutes/ExcludedRoutes may
        // contain physical interfaces and must never be interpreted as VPN adapters.
        Set([ipv4?["InterfaceName"] as? String, ipv6?["InterfaceName"] as? String].compactMap { $0 })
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
