import Darwin
import Foundation
import GuardCore
import OSLog
import SystemConfiguration

final class FirewallLoginWatcher {
    private static let log = Logger(subsystem: "io.github.anticlaude", category: "FirewallLogin")
    private let queue = DispatchQueue(label: PacketFirewallLogin.label)
    private let userID: uid_t
    private var trigger: PacketFirewallLoginTrigger
    private var store: SCDynamicStore?
    private var retryTimer: DispatchSourceTimer?

    init(userID: uid_t) {
        self.userID = userID
        let session = try? String(contentsOf: PacketFirewallLogin.sessionURL, encoding: .utf8)
        trigger = PacketFirewallLoginTrigger(userID: userID, started: session == String(userID))
    }

    func run() throws -> Never {
        var context = SCDynamicStoreContext(version: 0,
                                            info: Unmanaged.passUnretained(self).toOpaque(),
                                            retain: nil, release: nil, copyDescription: nil)
        guard let store = SCDynamicStoreCreate(nil, PacketFirewallLogin.label as CFString, { _, _, info in
            guard let info else { return }
            Unmanaged<FirewallLoginWatcher>.fromOpaque(info).takeUnretainedValue().evaluate()
        }, &context),
              SCDynamicStoreSetNotificationKeys(store, [SCDynamicStoreKeyCreateConsoleUser(nil)] as CFArray, nil),
              SCDynamicStoreSetDispatchQueue(store, queue) else {
            throw FirewallError("Could not observe macOS sign-ins.")
        }
        self.store = store
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .seconds(15), leeway: .seconds(2))
        timer.setEventHandler { self.evaluate() }
        retryTimer = timer
        timer.resume()
        dispatchMain()
    }

    private func evaluate() {
        autoreleasepool {
            guard PacketFirewallLogin.configuredUserID() == userID else { return }
            var consoleID: uid_t = 0
            let name = SCDynamicStoreCopyConsoleUser(store, &consoleID, nil) as String?
            let activeUser = name == nil || name == "loginwindow" ? nil : consoleID
            do {
                let shouldStart = trigger.shouldStart(consoleUserID: activeUser)
                if activeUser != userID, FileManager.default.fileExists(atPath: PacketFirewallLogin.sessionURL.path) {
                    try FileManager.default.removeItem(at: PacketFirewallLogin.sessionURL)
                }
                guard shouldStart else { return }
                try FirewallController.prepareRuntime()
                try FirewallController().startAtLogin()
                try String(userID).write(to: PacketFirewallLogin.sessionURL, atomically: true, encoding: .utf8)
                trigger.didStart()
                Self.log.notice("Firewall ready for the opted-in login.")
            } catch {
                Self.log.error("Could not start the firewall at login: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
