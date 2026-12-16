import Foundation

public enum PacketFirewallMode: String, Codable, Sendable {
    case automatic, block, stop

    public func permittedTunnels(in snapshot: VPNDetectionSnapshot) -> [TunnelInterface] {
        self == .automatic ? snapshot.trustedTunnels : []
    }
}

public struct PacketFirewallStatus: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case blocked, vpnOnly, failed, stopped
    }

    // Keep the service name so an already-running helper remains manageable.
    public static let label = "io.github.anticlaude.pf-test"
    public static let directory = URL(fileURLWithPath: "/private/var/run/" + label, isDirectory: true)
    public static let statusURL = directory.appendingPathComponent("status.json")

    public let mode: PacketFirewallMode
    public let phase: Phase
    public let updatedAt: TimeInterval

    public init(mode: PacketFirewallMode, phase: Phase, updatedAt: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        self.mode = mode
        self.phase = phase
        self.updatedAt = updatedAt
    }

    public func protectionState(hasVerifiedVPN: Bool, uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> ProtectionState {
        let age = uptime - updatedAt
        if phase == .stopped { return mode == .stop && age >= 0 ? .off : .needsAttention }
        guard mode != .stop else { return .needsAttention }
        guard age >= 0, age < 8 else { return .needsAttention }
        switch phase {
        case .blocked: return .blocked
        case .vpnOnly: return hasVerifiedVPN ? .ready : .checking
        case .failed, .stopped: return .needsAttention
        }
    }
}
