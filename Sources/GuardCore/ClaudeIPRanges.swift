import Foundation

public struct ClaudeIPRanges: Equatable, Codable, Sendable {
    public static let sourceURL = URL(string: "https://platform.claude.com/docs/en/api/ip-addresses.md")!
    public static let sourcePageURL = URL(string: "https://platform.claude.com/docs/en/api/ip-addresses#inbound-ip-addresses")!
    public static let bundled = try! ClaudeIPRanges(networks: [
        IPNetwork("160.79.104.0/23")!, IPNetwork("153.61.224.0/22")!, IPNetwork("2607:6bc0::/48")!
    ], checkedAt: nil)

    public let networks: [IPNetwork]
    public let checkedAt: Date?
    public enum SourceError: Error { case malformed, unsafeNetwork, missingFamily, excessiveRanges }

    public init(networks: [IPNetwork], checkedAt: Date?) throws {
        let unique = Set(networks)
        guard !unique.isEmpty, unique.count <= 64 else { throw SourceError.excessiveRanges }
        guard unique.allSatisfy(\.isSafePublishedRange) else { throw SourceError.unsafeNetwork }
        guard unique.contains(where: \.isIPv6), unique.contains(where: { !$0.isIPv6 }) else { throw SourceError.missingFamily }
        self.networks = unique.sorted()
        self.checkedAt = checkedAt
    }

    public static func parseOfficialMarkdown(_ data: Data, checkedAt: Date = Date()) throws -> Self {
        guard data.count <= 32 * 1024, let text = String(data: data, encoding: .utf8) else { throw SourceError.malformed }
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let starts = lines.indices.filter { lines[$0] == "## Inbound IP addresses" }
        guard starts.count == 1, let start = starts.first else { throw SourceError.malformed }
        let end = lines.indices.first(where: { $0 > start && lines[$0].hasPrefix("## ") }) ?? lines.endIndex
        var family: Bool?
        var seenFamilies = Set<Bool>()
        var inFence = false
        var networks: [IPNetwork] = []
        for line in lines[(start + 1)..<end] {
            if line.hasPrefix("### ") {
                guard !inFence else { throw SourceError.malformed }
                if line == "### IPv4" { family = false }
                else if line == "### IPv6" { family = true }
                else { family = nil }
                if let family, !seenFamilies.insert(family).inserted { throw SourceError.malformed }
            } else if line.hasPrefix("```") {
                guard family != nil else { throw SourceError.malformed }
                inFence.toggle()
            } else if inFence && !line.isEmpty {
                guard let family, let network = IPNetwork(line), network.isIPv6 == family else { throw SourceError.malformed }
                networks.append(network)
            }
        }
        guard !inFence else { throw SourceError.malformed }
        return try Self(networks: networks, checkedAt: checkedAt)
    }

    /// A source removal is not permission to weaken a running block policy.
    public func retainingPreviousBlocks(_ previous: Self) throws -> Self {
        try Self(networks: networks + previous.networks, checkedAt: checkedAt)
    }

    enum CodingKeys: String, CodingKey { case networks, checkedAt }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(networks: values.decode([IPNetwork].self, forKey: .networks),
                      checkedAt: values.decodeIfPresent(Date.self, forKey: .checkedAt))
    }
}
