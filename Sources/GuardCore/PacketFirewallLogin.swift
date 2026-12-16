import Foundation

public enum PacketFirewallLogin {
    public static let label = "io.github.anticlaude.firewall-login"
    public static let directory = URL(fileURLWithPath: "/Library/Application Support/io.github.anticlaude.firewall", isDirectory: true)
    public static let helperURL = directory.appendingPathComponent("AntiClaudeFirewall")
    public static let jobURL = URL(fileURLWithPath: "/Library/LaunchDaemons/\(label).plist")
    public static let sessionURL = PacketFirewallStatus.directory.appendingPathComponent("login-session")

    public static func job(for userID: UInt32) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": [helperURL.path, "login", String(userID)],
            "RunAtLoad": true,
            "KeepAlive": true,
            "ThrottleInterval": 10
        ]
    }

    public static func configuredUserID(at url: URL = jobURL) -> UInt32? {
        guard let data = try? Data(contentsOf: url),
              let job = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any],
              job["Label"] as? String == label,
              let arguments = job["ProgramArguments"] as? [String],
              arguments.count == 3, arguments[0] == helperURL.path, arguments[1] == "login",
              let userID = UInt32(arguments[2]), userID != 0 else { return nil }
        return userID
    }
}

/// Turning the firewall off during a login leaves it off until the opted-in account signs in again.
public struct PacketFirewallLoginTrigger {
    private let userID: UInt32
    private var started: Bool

    public init(userID: UInt32, started: Bool = false) {
        self.userID = userID
        self.started = started
    }

    public mutating func shouldStart(consoleUserID: UInt32?) -> Bool {
        guard consoleUserID == userID else {
            started = false
            return false
        }
        return !started
    }

    public mutating func didStart() { started = true }
}
