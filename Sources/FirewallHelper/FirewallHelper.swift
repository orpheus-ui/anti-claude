import Darwin
import Foundation
import GuardCore
import OSLog

@main enum FirewallHelper {
    static func main() {
        do {
            guard geteuid() == 0 else { throw FirewallError("Administrator access is required.") }
            let arguments = Array(CommandLine.arguments.dropFirst())
            let action = arguments.first
            if action == "login", arguments.count == 2, let userID = UInt32(arguments[1]), userID != 0 {
                try FirewallLoginWatcher(userID: userID).run()
            }

            let firewall = try FirewallController()
            if action == "watch" {
                firewall.watch()
            } else if let action, let mode = PacketFirewallMode(rawValue: action) {
                try firewall.setMode(mode)
            } else {
                throw FirewallError("Unknown firewall action.")
            }
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(EXIT_FAILURE)
        }
    }
}

struct FirewallError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

final class FirewallController {
    private static let anchor = "com.apple/000.anti-claude-core"
    private static let service = "system/" + PacketFirewallStatus.label
    private static let expectedMainRules = """
    scrub-anchor "com.apple/*" all fragment reassemble
    anchor "com.apple/*" all
    """
    private static let denyLabels = Set(["ac-core-dst-v4", "ac-core-src-v4", "ac-core-dst-v6", "ac-core-src-v6"])
    private static let log = Logger(subsystem: "io.github.anticlaude", category: "FirewallTest")
    private let directory = PacketFirewallStatus.directory
    private let denyPolicy: String
    private let lock: Int32

    private var tokenURL: URL { directory.appendingPathComponent("token") }
    private var modeURL: URL { directory.appendingPathComponent("mode") }
    private var jobURL: URL { directory.appendingPathComponent("watch.plist") }
    private var helperURL: URL { directory.appendingPathComponent("AntiClaudeFirewall") }
    private var rulesURL: URL { directory.appendingPathComponent("rules.pf") }
    private var previousRules: String?
    private var previousTunnels: [TunnelInterface]?
    private var previousMode: PacketFirewallMode?
    private var lastError: String?
    private var lastPhase: PacketFirewallStatus.Phase?

    init() throws {
        denyPolicy = try CoreFirewallPolicy(verifiedTunnels: []).rules
        lock = open(directory.appendingPathComponent("operation.lock").path, O_CREAT | O_NOFOLLOW | O_CLOEXEC | O_RDWR, 0o600)
        guard lock >= 0 else { throw FirewallError("Could not open the firewall lock.") }
    }

    deinit { close(lock) }

    static func prepareRuntime() throws {
        let path = PacketFirewallStatus.directory.path
        guard mkdir(path, 0o711) == 0 || errno == EEXIST else {
            throw FirewallError("Could not create the firewall runtime directory.")
        }
        var info = stat()
        guard lstat(path, &info) == 0, info.st_uid == 0, info.st_mode & S_IFMT == S_IFDIR,
              [0o700, 0o711].contains(info.st_mode & 0o7777), chmod(path, 0o711) == 0 else {
            throw FirewallError("Unexpected firewall directory permissions.")
        }
    }

    func setMode(_ mode: PacketFirewallMode) throws {
        try locked {
            if mode == .stop { try stop() }
            else { try start(mode) }
        }
    }

    func startAtLogin() throws {
        try locked {
            // Leave an existing session and its selected mode intact.
            if jobIsLoaded, FileManager.default.fileExists(atPath: modeURL.path) { return }
            let staged = directory.appendingPathComponent("login-helper-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: staged) }
            try FileManager.default.copyItem(at: PacketFirewallLogin.helperURL, to: staged)
            try setPermissions(0o700, on: staged)
            guard rename(staged.path, helperURL.path) == 0 else {
                throw FirewallError("Could not prepare the firewall helper at login.")
            }
            try start(.automatic)
        }
    }

    private func start(_ mode: PacketFirewallMode) throws {
        try verifyMainRules()
        _ = try readOwnRules()
        try validate(denyPolicy)
        if FileManager.default.fileExists(atPath: PacketFirewallStatus.statusURL.path) {
            try FileManager.default.removeItem(at: PacketFirewallStatus.statusURL)
        }
        // Establish the default deny before accepting VPN exceptions.
        try load(denyPolicy)
        try enable()
        try clearClaudeStates()
        try installJobIfNeeded()
        try write(mode.rawValue, to: modeURL)
        try publish(mode, .blocked)

        if !jobIsLoaded {
            try run("/bin/launchctl", ["bootstrap", "system", jobURL.path])
        }
    }

    func watch() {
        while !Task.isCancelled {
            do {
                let shouldContinue = try autoreleasepool {
                    try locked {
                        guard let value = try? String(contentsOf: modeURL, encoding: .utf8),
                              let mode = PacketFirewallMode(rawValue: value), mode != .stop else { return false }
                        do {
                            try refresh(mode)
                            lastError = nil
                        } catch {
                            previousRules = nil
                            try publish(mode, .failed)
                            let message = error.localizedDescription
                            if lastError != message {
                                Self.log.error("\(message, privacy: .public)")
                                lastError = message
                            }
                        }
                        return true
                    }
                }
                if !shouldContinue { return }
            } catch {
                Self.log.error("\(error.localizedDescription, privacy: .public)")
                return
            }
            Thread.sleep(forTimeInterval: 1)
        }
    }

    private func refresh(_ mode: PacketFirewallMode) throws {
        let tunnels = mode.permittedTunnels(in: VPNDetector.capture())
        try verifyMainRules()
        let currentRules = try readOwnRules()
        if previousMode != mode || previousTunnels != tunnels || previousRules != currentRules || !pfEnabled() {
            try load(denyPolicy)
            try enable()
            try clearClaudeStates()
            if !tunnels.isEmpty, mode.permittedTunnels(in: VPNDetector.capture()) == tunnels {
                let policy = try CoreFirewallPolicy(verifiedTunnels: tunnels).rules
                try load(policy)
                previousTunnels = tunnels
            } else {
                previousTunnels = []
            }
            previousRules = try readOwnRules()
            previousMode = mode
        }
        try publish(mode, previousTunnels?.isEmpty == false ? .vpnOnly : .blocked)
    }

    private func stop() throws {
        _ = try readOwnRules()
        // Disable the desired mode while holding the same lock as the watcher.
        if FileManager.default.fileExists(atPath: modeURL.path) {
            try FileManager.default.removeItem(at: modeURL)
        }
        if jobIsLoaded {
            try run("/bin/launchctl", ["bootout", Self.service])
        }
        try load("")
        if let token = try readToken(), try referenceExists(token) {
            try pf(["-X", token])
        }
        for url in [tokenURL, jobURL] {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        }
        try publish(.stop, .stopped)
    }

    private var jobIsLoaded: Bool {
        (try? run("/bin/launchctl", ["print", Self.service])) != nil
    }

    private func installJobIfNeeded() throws {
        guard !jobIsLoaded else { return }
        let job: [String: Any] = [
            "Label": PacketFirewallStatus.label,
            "ProgramArguments": [helperURL.path, "watch"],
            "RunAtLoad": true,
            "KeepAlive": ["PathState": [modeURL.path: true]],
            "ThrottleInterval": 2
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0)
        try data.write(to: jobURL, options: .atomic)
        try setPermissions(0o644, on: jobURL)
    }

    private func verifyMainRules() throws {
        guard try pf(["-s", "rules"]) == Self.expectedMainRules else {
            throw FirewallError("The active macOS PF ruleset differs from the supported baseline.")
        }
    }

    private func readOwnRules() throws -> String {
        let rules = try pf(["-a", Self.anchor, "-s", "rules"])
        if rules.isEmpty { return rules }
        let lines = rules.split(separator: "\n")
        let blocks = lines.filter { $0.hasPrefix("block drop quick ") }
        let labels = Set(blocks.compactMap { $0.split(separator: "\"").dropFirst().first.map(String.init) })
        guard blocks.count == Self.denyLabels.count, labels == Self.denyLabels,
              lines.allSatisfy({ $0.hasPrefix("block drop quick ") ||
                  ($0.hasPrefix("pass quick on ") && $0.hasSuffix(" no state")) }) else {
            throw FirewallError("The Claude firewall anchor contains unexpected rules.")
        }
        return rules
    }

    private func validate(_ policy: String) throws {
        try write(policy, to: rulesURL)
        try pf(["-n", "-p", "/dev/null", "-a", Self.anchor, "-f", rulesURL.path])
    }

    private func load(_ policy: String) throws {
        try write(policy, to: rulesURL)
        try pf(["-a", Self.anchor, "-f", rulesURL.path])
    }

    private func clearClaudeStates() throws {
        for network in ClaudeIPRanges.bundled.networks {
            try pf(["-k", network.notation])
            try pf(["-k", network.isIPv6 ? "::/0" : "0.0.0.0/0", "-k", network.notation])
        }
    }

    private func pfEnabled() -> Bool {
        (try? pf(["-s", "info"]))?.hasPrefix("Status: Enabled") == true
    }

    private func enable() throws {
        if let token = try readToken(), try referenceExists(token), pfEnabled() { return }
        let output = try pf(["-E"])
        guard let token = output.split(separator: "\n")
            .first(where: { $0.hasPrefix("Token") })?.split(whereSeparator: \.isWhitespace).last,
              UInt64(token) != nil else { throw FirewallError("PF did not return an enable reference.") }
        try write(String(token), to: tokenURL)
    }

    private func readToken() throws -> String? {
        guard FileManager.default.fileExists(atPath: tokenURL.path) else { return nil }
        let token = try String(contentsOf: tokenURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        guard UInt64(token) != nil else { throw FirewallError("Invalid firewall enable reference.") }
        return token
    }

    private func referenceExists(_ token: String) throws -> Bool {
        try pf(["-s", "References"]).split(whereSeparator: \.isWhitespace).contains(Substring(token))
    }

    private func write(_ value: String, to url: URL) throws {
        try value.write(to: url, atomically: true, encoding: .utf8)
        try setPermissions(0o600, on: url)
    }

    private func publish(_ mode: PacketFirewallMode, _ phase: PacketFirewallStatus.Phase) throws {
        let data = try JSONEncoder().encode(PacketFirewallStatus(mode: mode, phase: phase))
        try data.write(to: PacketFirewallStatus.statusURL, options: .atomic)
        try setPermissions(0o644, on: PacketFirewallStatus.statusURL)
        if phase != lastPhase {
            Self.log.notice("Firewall phase: \(phase.rawValue, privacy: .public)")
            lastPhase = phase
        }
    }

    private func setPermissions(_ permissions: Int, on url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
    }

    private func locked<T>(_ operation: () throws -> T) throws -> T {
        guard flock(lock, LOCK_EX) == 0 else { throw FirewallError("Could not lock the firewall.") }
        defer { flock(lock, LOCK_UN) }
        return try operation()
    }

    @discardableResult private func pf(_ arguments: [String]) throws -> String {
        try run("/sbin/pfctl", arguments)
    }

    @discardableResult private func run(_ executable: String, _ arguments: [String]) throws -> String {
        let command = Process()
        command.executableURL = URL(fileURLWithPath: executable)
        command.arguments = arguments
        command.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        let mergeOutput = executable == "/sbin/pfctl" && arguments == ["-E"]
        // Commands run under the controller lock. Close captures explicitly on
        // every iteration of the long-running watcher.
        let output = try captureFile(named: "command-output")
        defer { try? output.close() }
        let errors = try captureFile(named: "command-errors")
        defer { try? errors.close() }
        command.standardOutput = output
        command.standardError = mergeOutput ? output : errors
        try command.run()
        command.waitUntilExit()
        try output.seek(toOffset: 0)
        let data = try output.readToEnd() ?? Data()
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard command.terminationStatus == 0 else {
            try errors.seek(toOffset: 0)
            let errorData = mergeOutput ? data : try errors.readToEnd() ?? Data()
            let details = String(decoding: errorData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw FirewallError(details.isEmpty ? "macOS could not update the firewall." : details)
        }
        return text
    }

    private func captureFile(named name: String) throws -> FileHandle {
        let path = directory.appendingPathComponent(name).path
        let descriptor = open(path, O_CREAT | O_NOFOLLOW | O_CLOEXEC | O_TRUNC | O_RDWR, 0o600)
        guard descriptor >= 0 else { throw FirewallError("Could not capture a firewall command result.") }
        return FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }
}
