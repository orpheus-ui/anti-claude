import Foundation
import GuardCore

@main enum VPNDiagnostic {
    static func main() throws {
        let snapshot = VPNDetector.capture()
        let verifiedIDs = Set(snapshot.connectedServices.map(\.id))
        let result: [String: Any] = [
            "detectionAvailable": snapshot.isAvailable,
            "connectedVPN": snapshot.providerLabel,
            "verifiedTunnelCount": snapshot.trustedTunnels.count,
            "services": snapshot.services.map { ["name": $0.name, "state": $0.state.label,
                                                   "interfaceVerified": verifiedIDs.contains($0.id)] as [String: Any] }
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }
}
