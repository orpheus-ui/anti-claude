import Foundation

public enum GuardConstants {
    public static let extensionIdentifier = "io.github.anticlaude.AntiClaude.Filter"
    public static let domains = ["claude.ai", "claude.com", "anthropic.com", "claudeusercontent.com"]
}

public struct FlowIdentity: Sendable {
    public var signingIdentifier: String?
    public var hostname: String?

    public init(signingIdentifier: String?, hostname: String?) {
        self.signingIdentifier = signingIdentifier
        self.hostname = hostname
    }
}

public enum FlowScope: String, Sendable {
    case claude, browser, unattributed, unrelated
}

public struct GuardPolicy: Sendable {
    public init() {}

    public func scope(of flow: FlowIdentity) -> FlowScope {
        let id = flow.signingIdentifier?.lowercased()
        if let id, id == "com.anthropic.claudefordesktop" || id.hasPrefix("com.anthropic.claudefordesktop.")
            || id == "claude" || id.hasPrefix("com.anthropic.claude.") {
            return .claude
        }
        if let host = flow.hostname, Self.isClaudeDomain(host) { return .claude }
        // All browser connections require a verified VPN interface. Hostnames can be absent,
        // and HTTP/2 coalescing can reuse a connection for a different hostname.
        let browsers = ["com.apple.safari", "com.apple.webkit", "com.google.chrome",
                        "com.brave.browser", "com.microsoft.edgemac", "org.mozilla.firefox",
                        "org.mozilla.nightly", "company.thebrowser.browser", "company.thebrowser.dia",
                        "app.zen-browser.zen", "org.chromium.chromium", "com.vivaldi.vivaldi",
                        "com.operasoftware.opera"]
        if let id, browsers.contains(where: { id == $0 || id.hasPrefix($0 + ".") }) { return .browser }
        // No attribution is not permission to bypass the policy.
        if id == nil || id?.isEmpty == true { return .unattributed }
        return .unrelated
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

public struct ProviderHealth: Codable, Sendable {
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
