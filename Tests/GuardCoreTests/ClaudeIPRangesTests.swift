import Foundation
import Testing
@testable import GuardCore

struct ClaudeIPRangesTests {
    private var fixture: String {
        [
            "# Synthetic parser fixture",
            "## Outbound IP addresses",
            "### IPv4", "```text", "160.79.104.0/21", "153.61.208.0/20", "```",
            "## Inbound IP addresses",
            "### IPv4", "```text wrap", "160.79.104.0/23", "153.61.224.0/22", "```",
            "### IPv6", "```text wrap", "2607:6bc0::/48", "```",
            "## Phased-out IP addresses",
            "```text", "34.162.46.92/32", "```"
        ].joined(separator: "\n")
    }

    @Test func readsClientDestinationsAndIgnoresOutboundAndRetiredRanges() throws {
        let value = try ClaudeIPRanges.parseOfficialMarkdown(Data(fixture.utf8))
        #expect(value.networks == ClaudeIPRanges.bundled.networks)
        #expect(!value.networks.contains(IPNetwork("160.79.104.0/21")!))
        #expect(!value.networks.contains(IPNetwork("34.162.46.92/32")!))
    }

    @Test(arguments: ["0.0.0.0/0", "10.0.0.0/16", "127.0.0.0/16", "192.168.0.0/16",
                      "160.79.104.1/23", "160.79.104.0/23\nblock drop all"])
    func unsafeOrInjectedNetworksCannotBecomeFirewallData(_ network: String) {
        let text = fixture.replacingOccurrences(of: "160.79.104.0/23", with: network)
        #expect(throws: (any Error).self) { try ClaudeIPRanges.parseOfficialMarkdown(Data(text.utf8)) }
    }

    @Test func missingDuplicateOrIncompleteSectionsFailClosed() {
        for text in [
            fixture.replacingOccurrences(of: "## Inbound IP addresses", with: "## Other addresses"),
            fixture + "\n## Inbound IP addresses\n",
            fixture.replacingOccurrences(of: "2607:6bc0::/48", with: ""),
            fixture.replacingOccurrences(of: "### IPv6", with: "### Unknown family")
        ] {
            #expect(throws: (any Error).self) { try ClaudeIPRanges.parseOfficialMarkdown(Data(text.utf8)) }
        }
    }

    @Test func malformedOrUnsafeCacheIsRejected() {
        let json = #"{"networks":["0.0.0.0/0","::/0"]}"#
        #expect(throws: (any Error).self) { try JSONDecoder().decode(ClaudeIPRanges.self, from: Data(json.utf8)) }
        #expect(throws: (any Error).self) { try ClaudeIPRanges.parseOfficialMarkdown(Data(repeating: 65, count: 32769)) }
    }

    @Test func sourceRemovalDoesNotAutomaticallyRemoveAnExistingBlock() throws {
        let candidate = try ClaudeIPRanges(networks: [IPNetwork("160.79.104.0/23")!, IPNetwork("2607:6bc0::/48")!],
                                           checkedAt: Date())
        let retained = try candidate.retainingPreviousBlocks(.bundled)
        #expect(retained.networks == ClaudeIPRanges.bundled.networks)
    }

    @Test func CIDRBoundariesIncludeBothEndsAndNormalizeIPv6() throws {
        let v4 = try #require(IPNetwork("160.79.104.0/23"))
        #expect(v4.contains(GuardIPAddress(text: "160.79.104.0")!))
        #expect(v4.contains(GuardIPAddress(text: "160.79.105.255")!))
        #expect(!v4.contains(GuardIPAddress(text: "160.79.106.0")!))
        #expect(IPNetwork("2607:6BC0:0000::/48")?.notation == "2607:6bc0::/48")
        #expect(IPNetwork("2607:6bc0::1/48") == nil)
    }
}
