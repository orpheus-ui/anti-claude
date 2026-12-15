import Foundation
import Testing
@testable import GuardCore

struct DesktopTimeZoneTests {
    @Test(arguments: ["Canada", "America/Unknown", "/etc/localtime", ":America/Toronto", "America/Toronto\n", "TZ=UTC"])
    func rejectsInvalidLaunchOverrides(_ identifier: String) {
        #expect(DesktopTimeZone(identifier: identifier) == nil)
    }

    @Test func canadianChoicesUseRegionalRulesRatherThanFixedOffsets() throws {
        let january = try #require(ISO8601DateFormatter().date(from: "2026-01-15T12:00:00Z"))
        let july = try #require(ISO8601DateFormatter().date(from: "2026-07-15T12:00:00Z"))
        let toronto = try #require(TimeZone(identifier: "America/Toronto"))
        let regina = try #require(TimeZone(identifier: "America/Regina"))
        #expect(toronto.secondsFromGMT(for: january) == -5 * 3600)
        #expect(toronto.secondsFromGMT(for: july) == -4 * 3600)
        #expect(regina.secondsFromGMT(for: january) == -6 * 3600)
        #expect(regina.secondsFromGMT(for: july) == -6 * 3600)
        #expect(DesktopTimeZone.canada.contains { $0.identifier == "America/Regina" })
        #expect(DesktopTimeZone.all.allSatisfy { !$0.label.isEmpty })
    }

    @Test(arguments: [("  VANCOUVER  ", "America/Vancouver"), ("America/New_York", "America/New_York"),
                      ("St. John's", "America/St_Johns"), ("UTC", "UTC")])
    func findsTimezonesByCityAndRegion(query: String, identifier: String) {
        #expect(DesktopTimeZone.search(query).contains { $0.identifier == identifier })
        #expect(DesktopTimeZone.search("no such timezone").isEmpty)
    }
}
