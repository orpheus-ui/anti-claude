import Foundation

/// A validated per-launch timezone request. It never changes the system timezone.
public struct DesktopTimeZone: Equatable, Hashable, Sendable, Identifiable {
    public let identifier: String?
    public var id: String { identifier ?? "system" }

    private init(validatedIdentifier: String?) {
        identifier = validatedIdentifier
    }

    public static let system = DesktopTimeZone(validatedIdentifier: nil)
    private static let known = Set(TimeZone.knownTimeZoneIdentifiers).union(["UTC"])

    public init?(identifier: String) {
        guard Self.known.contains(identifier) else { return nil }
        self.init(validatedIdentifier: identifier)
    }

    public var label: String {
        guard let identifier else { return "Use Mac timezone" }
        if identifier == "UTC" { return "UTC" }
        let city = identifier.split(separator: "/").dropFirst().joined(separator: " / ")
        return (city.isEmpty ? identifier : city).replacingOccurrences(of: "_", with: " ")
    }

    /// Launch Services receives only this override, never the controller's environment.
    public var launchEnvironment: [String: String] {
        identifier.map { ["TZ": $0] } ?? [:]
    }

    public static let canada: [DesktopTimeZone] = [
        "America/Toronto", "America/Vancouver", "America/Edmonton", "America/Winnipeg",
        "America/Regina", "America/Halifax", "America/St_Johns"
    ].compactMap(DesktopTimeZone.init(identifier:))

    public static let all: [DesktopTimeZone] = known.sorted().compactMap(DesktopTimeZone.init(identifier:))
    public static let regions = Array(Set(all.compactMap { $0.identifier?.split(separator: "/").first.map(String.init) })).sorted()

    public static func inRegion(_ region: String) -> [DesktopTimeZone] {
        all.filter { $0.identifier?.split(separator: "/").first.map(String.init) == region }
    }
}
