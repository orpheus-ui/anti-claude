import Foundation
#if SWIFT_PACKAGE
import GuardCore
#endif

enum VPNTimeZoneClient {
    enum LookupError: LocalizedError {
        case noVerifiedTunnel, ambiguousTunnel, tunnelChanged, unavailable, rateLimited

        var errorDescription: String? {
            switch self {
            case .noVerifiedTunnel: return "Connect a verifiable VPN before matching its timezone."
            case .ambiguousTunnel: return "Multiple VPN paths are connected. Choose a manual timezone."
            case .tunnelChanged: return "The VPN changed during lookup. Retry or choose a manual timezone."
            case .unavailable: return "VPN timezone lookup unavailable. Retry or choose a manual timezone."
            case .rateLimited: return "The timezone service’s shared-IP limit was reached. Choose a manual timezone."
            }
        }
    }

    static func lookup(tunnel: TunnelInterface) async throws -> VPNTimeZoneMatch {
        try verify(tunnel)
        do {
            let result = try await VPNBoundHTTPS.fetch(.timezone, tunnel: tunnel)
            try verify(tunnel)
            return try VPNTimeZoneMatch.decode(result)
        } catch VPNBoundHTTPS.RequestError.rateLimited { throw LookupError.rateLimited }
        catch VPNBoundHTTPS.RequestError.tunnelUnavailable { throw LookupError.tunnelChanged }
        catch { throw LookupError.unavailable }
    }

    private static func verify(_ tunnel: TunnelInterface) throws {
        let tunnels = VPNDetector.capture().trustedTunnels
        guard !tunnels.isEmpty else { throw LookupError.noVerifiedTunnel }
        guard tunnels.count == 1 else { throw LookupError.ambiguousTunnel }
        guard tunnels == [tunnel] else { throw LookupError.tunnelChanged }
    }

}
