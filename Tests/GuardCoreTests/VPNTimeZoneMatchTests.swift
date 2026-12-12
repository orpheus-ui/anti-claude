import Foundation
import Testing
@testable import GuardCore

struct VPNTimeZoneMatchTests {
    @Test func linkLocalIPv4DoesNotPreventAnIPv6VPNLookup() {
        let ipv6 = TunnelInterface(name: "utun8", index: 20, addresses: ["169.254.1.1", "2001:db8::2"])
        let ipv4 = TunnelInterface(name: "utun8", index: 20, addresses: ["192.0.2.10", "2001:db8::2"])
        #expect(VPNTimeZoneMatch.useIPv6(for: ipv6))
        #expect(!VPNTimeZoneMatch.useIPv6(for: ipv4))
    }

    @Test func acceptsIANAIdentifierAndIgnoresUnneededLocationMetadata() throws {
        let data = Data(#"{"ip":"198.51.100.20","city":"Toronto","country":"Canada","timezone":"America/Toronto"}"#.utf8)
        #expect(try VPNTimeZoneMatch.decode(data).timeZone.identifier == "America/Toronto")
    }

    @Test(arguments: [#"{"country":"Canada"}"#, #"{"timezone":"Canada"}"#,
                      #"{"timezone":"America/Toronto","is_bogon":true}"#, #"{"error":"rate limited"}"#])
    func missingOrUnusableTimezoneNeverBecomesTheSystemDefault(_ json: String) {
        #expect(throws: (any Error).self) { try VPNTimeZoneMatch.decode(Data(json.utf8)) }
    }

    @Test(arguments: ["127.0.0.1", "10.0.0.1", "169.254.1.1", "100.64.0.1", "192.0.2.10", "203.0.113.10", "https://example.com"])
    func rejectsDNSAnswersThatCouldRedirectToLocalOrInvalidAddresses(_ address: String) {
        let data = Data("{\"Status\":0,\"Answer\":[{\"type\":1,\"data\":\"\(address)\"}]}".utf8)
        #expect(throws: (any Error).self) { try VPNTimeZoneMatch.dnsAddress(data, ipv6: false) }
    }

    @Test func acceptsCorrectFamilyOnlyAndRejectsDNSFailure() throws {
        let data = Data(#"{"Status":0,"Answer":[{"type":1,"data":"1.1.1.1"},{"type":28,"data":"2606:4700:4700::1111"}]}"#.utf8)
        #expect(try VPNTimeZoneMatch.dnsAddress(data, ipv6: false) == "1.1.1.1")
        #expect(try VPNTimeZoneMatch.dnsAddress(data, ipv6: true) == "2606:4700:4700::1111")
        #expect(throws: (any Error).self) { try VPNTimeZoneMatch.dnsAddress(Data(#"{"Status":3}"#.utf8), ipv6: false) }
    }
}
