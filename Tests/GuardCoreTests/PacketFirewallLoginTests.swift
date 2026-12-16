import Foundation
import Testing
@testable import GuardCore

struct PacketFirewallLoginTests {
    @Test func loginRequiresOptedInConsoleAccount() {
        var trigger = PacketFirewallLoginTrigger(userID: 501)
        let beforeStart = [nil, 502, 501, 501].map { trigger.shouldStart(consoleUserID: $0) }
        // The same login can be retried until startup succeeds.
        #expect(beforeStart == [false, false, true, true])
        trigger.didStart()
        let afterStart = [501, nil, 501].map { trigger.shouldStart(consoleUserID: $0) }
        #expect(afterStart == [false, false, true])
    }

    @Test func serviceRestartRespectsAlreadyHandledLogin() {
        var trigger = PacketFirewallLoginTrigger(userID: 501, started: true)
        let decisions = [501, 502, 501].map { trigger.shouldStart(consoleUserID: $0) }
        #expect(decisions == [false, false, true])
    }

    @Test func startupIsOffUntilConfiguredForAnAccount() throws {
        let job = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: job) }
        #expect(PacketFirewallLogin.configuredUserID(at: job) == nil)
        let data = try PropertyListSerialization.data(fromPropertyList: PacketFirewallLogin.job(for: 501),
                                                      format: .xml, options: 0)
        try data.write(to: job)
        #expect(PacketFirewallLogin.configuredUserID(at: job) == 501)
    }
}
