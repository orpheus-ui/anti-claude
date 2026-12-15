import Foundation

public enum GuardConstants {
    public static let extensionIdentifier = "io.github.anticlaude.AntiClaude.Filter"
    public static let domains = ["claude.ai", "claude.com", "anthropic.com", "claudeusercontent.com"]
}

public struct FlowIdentity: Sendable {
    public var signingIdentifier: String?
    public var processSigningIdentifier: String?
    public var hostname: String?
    public var remoteAddress: GuardIPAddress?

    public init(signingIdentifier: String?, hostname: String?, remoteAddress: GuardIPAddress? = nil,
                processSigningIdentifier: String? = nil) {
        self.signingIdentifier = signingIdentifier
        self.processSigningIdentifier = processSigningIdentifier
        self.hostname = hostname
        self.remoteAddress = remoteAddress
    }
}

public enum FlowScope: String, Sendable {
    case claude, unrelated
}

public struct GuardPolicy: Sendable {
    public init() {}

    public func scope(of flow: FlowIdentity) -> FlowScope {
        if Self.isClaudeProcess(flow.signingIdentifier) || Self.isClaudeProcess(flow.processSigningIdentifier) {
            return .claude
        }
        if let host = flow.hostname, Self.isClaudeDomain(host) { return .claude }
        if let address = flow.remoteAddress,
           ClaudeIPRanges.bundled.networks.contains(where: { $0.contains(address) }) { return .claude }
        // This product has Claude-only scope. An unknown hostname or process is
        // insufficient grounds to block an unrelated app or the whole browser.
        // Hidden destinations and reused connections remain a coverage limitation.
        return .unrelated
    }

    private static func isClaudeProcess(_ identifier: String?) -> Bool {
        guard let id = identifier?.lowercased() else { return false }
        return id == "com.anthropic.claudefordesktop" || id.hasPrefix("com.anthropic.claudefordesktop.")
            || id == "com.anthropic.claude-code" || id == "claude" || id.hasPrefix("com.anthropic.claude.")
    }

    public static func isClaudeDomain(_ value: String) -> Bool {
        let host = value.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return GuardConstants.domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

public struct GuardConfiguration: Codable, Equatable, Sendable {
    public var revision: String
    public let policy: String
    public init(revision: String = UUID().uuidString) { self.revision = revision; self.policy = "automatic-vpn" }

    private enum CodingKeys: String, CodingKey { case revision, policy }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        revision = try values.decode(String.self, forKey: .revision)
        policy = try values.decodeIfPresent(String.self, forKey: .policy) ?? "automatic-vpn"
        // Legacy manually selected adapters are deliberately ignored on migration.
        guard policy == "automatic-vpn" else {
            throw DecodingError.dataCorruptedError(forKey: .policy, in: values, debugDescription: "Unsupported VPN policy")
        }
    }

    public var vendorDictionary: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return ["configuration": data]
    }

    public static func decode(_ dictionary: [String: Any]?) -> Self {
        guard let data = dictionary?["configuration"] as? Data,
              let config = try? JSONDecoder().decode(Self.self, from: data) else { return .init() }
        return config
    }
}

public struct ProviderHealth: Codable, Equatable, Sendable {
    public var dataReady: Bool
    public var packetReady: Bool
    public var tunnelAvailable: Bool
    public var guardedAddressCount: Int
    public var saturated: Bool
    public var configurationRevision: String?
    public var vpnDetection: VPNDetectionSnapshot

    public var ready: Bool {
        dataReady && packetReady && tunnelAvailable && !saturated && !vpnDetection.trustedTunnels.isEmpty
    }
    public init(dataReady: Bool = false, packetReady: Bool = false, tunnelAvailable: Bool = false,
                guardedAddressCount: Int = 0, saturated: Bool = false, configurationRevision: String? = nil,
                vpnDetection: VPNDetectionSnapshot = .init()) {
        self.dataReady = dataReady
        self.packetReady = packetReady
        self.tunnelAvailable = tunnelAvailable
        self.guardedAddressCount = guardedAddressCount
        self.saturated = saturated
        self.configurationRevision = configurationRevision
        self.vpnDetection = vpnDetection
    }
}

// Status only. The browser companion cannot change settings or disable filtering.
@objc(ACGuardStatusProtocol) public protocol GuardStatusProtocol {
    func readHealth(reply: @escaping (Data) -> Void)
}
