import Foundation

public struct ReleaseVersion: Comparable, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: [String]
    public let display: String
    public var isPrerelease: Bool { !prerelease.isEmpty }

    public init?(_ input: String) {
        let value = input.hasPrefix("v") ? String(input.dropFirst()) : input
        guard !value.isEmpty, value.count <= 128 else { return nil }
        let build = value.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
        func validIdentifiers(_ text: Substring) -> Bool {
            text.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { item in
                !item.isEmpty && item.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 }
            }
        }
        if build.count == 2 && !validIdentifiers(build[1]) { return nil }
        let parts = build[0].split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let numbers = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        guard numbers.count == 3, numbers.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) }
            && ($0 == "0" || !$0.hasPrefix("0")) }),
              let major = Int(numbers[0]), let minor = Int(numbers[1]), let patch = Int(numbers[2]) else { return nil }
        let identifiers = parts.count == 2 ? parts[1].split(separator: ".", omittingEmptySubsequences: false).map(String.init) : []
        if parts.count == 2 {
            guard validIdentifiers(parts[1]), identifiers.allSatisfy({ identifier in
                !identifier.utf8.allSatisfy { (48...57).contains($0) } || identifier == "0" || !identifier.hasPrefix("0")
            }) else { return nil }
        }
        self.major = major; self.minor = minor; self.patch = patch
        prerelease = identifiers
        display = String(build[0])
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.major == rhs.major && lhs.minor == rhs.minor && lhs.patch == rhs.patch && lhs.prerelease == rhs.prerelease
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        if lhs.prerelease.isEmpty || rhs.prerelease.isEmpty { return !lhs.prerelease.isEmpty && rhs.prerelease.isEmpty }
        for (a, b) in zip(lhs.prerelease, rhs.prerelease) where a != b {
            let aNumeric = a.utf8.allSatisfy { (48...57).contains($0) }
            let bNumeric = b.utf8.allSatisfy { (48...57).contains($0) }
            if aNumeric != bNumeric { return aNumeric }
            if aNumeric && a.count != b.count { return a.count < b.count }
            return a < b
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}

public struct ReleaseNotice: Equatable, Sendable {
    public let version: ReleaseVersion
    public let pageURL: URL
}

public enum ReleaseFeed {
    public static let repository = "orpheus-ui/anti-claude"
    public static let endpoint = URL(string: "https://api.github.com/repos/orpheus-ui/anti-claude/releases?per_page=20")!

    private struct Entry: Decodable {
        let tag_name: String
        let html_url: URL
        let draft: Bool
        let prerelease: Bool
    }

    public static func newerRelease(in data: Data, than current: ReleaseVersion) throws -> ReleaseNotice? {
        let releases = try JSONDecoder().decode([Entry].self, from: data)
        return releases.compactMap { entry -> ReleaseNotice? in
            guard !entry.draft, let version = ReleaseVersion(entry.tag_name), version > current,
                  entry.prerelease == version.isPrerelease,
                  current.isPrerelease || !version.isPrerelease,
                  entry.html_url.scheme == "https", entry.html_url.host == "github.com",
                  entry.html_url.port == nil, entry.html_url.user == nil, entry.html_url.password == nil,
                  entry.html_url.query == nil, entry.html_url.fragment == nil,
                  entry.html_url.path == "/\(repository)/releases/tag/\(entry.tag_name)" else { return nil }
            return .init(version: version, pageURL: entry.html_url)
        }.max { $0.version < $1.version }
    }
}
