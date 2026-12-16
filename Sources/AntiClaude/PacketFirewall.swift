import CryptoKit
import Darwin
import Foundation
#if SWIFT_PACKAGE
import GuardCore
#endif

enum PacketFirewall {
    enum CommandError: LocalizedError {
        case missingHelper, commandFailed(String)

        var errorDescription: String? {
            switch self {
            case .missingHelper: return "The firewall helper is missing. Rebuild or reinstall Anti-Claude."
            case .commandFailed(let message): return message
            }
        }
    }

    static func apply(_ mode: PacketFirewallMode) throws {
        let label = quote("system/" + PacketFirewallStatus.label)
        try runAsAdministrator("""
        \(environment)
        runtime=\(quote(PacketFirewallStatus.directory.path))
        if [ ! -d "$runtime" ]; then mkdir -m 711 "$runtime"; fi
        [ ! -L "$runtime" ] || exit 1
        case "$(stat -f '%u:%Lp' "$runtime")" in
          0:700) chmod 711 "$runtime" ;;
          0:711) ;;
          *) fail 'Unexpected firewall directory permissions.' ;;
        esac
        \(try stageHelper(in: "$runtime"))
        previous=$(shasum -a 256 "$runtime/AntiClaudeFirewall" 2>/dev/null | awk '{print $1}')
        restart_watcher=0
        if [ "$previous" != "$expected" ] && launchctl print \(label) >/dev/null 2>&1; then
          restart_watcher=1
        fi
        mv -f "$staged" "$runtime/AntiClaudeFirewall"
        "$runtime/AntiClaudeFirewall" \(quote(mode.rawValue))
        if [ "$restart_watcher" = 1 ] && [ \(quote(mode.rawValue)) != stop ]; then
          launchctl kickstart -k \(label)
        fi
        """)
    }

    static func setStartAtLogin(_ enabled: Bool) throws {
        let userID = getuid()
        let preflight = """
        \(environment)
        directory=\(quote(PacketFirewallLogin.directory.path))
        job=\(quote(PacketFirewallLogin.jobURL.path))
        helper=\(quote(PacketFirewallLogin.helperURL.path))
        service=\(quote("system/" + PacketFirewallLogin.label))
        [ ! -L "$job" ] && [ ! -L "$directory" ] || fail 'Unexpected firewall login configuration.'
        if [ -e "$directory" ]; then
          [ -d "$directory" ] && [ "$(stat -f '%u:%Lp' "$directory")" = '0:700' ] ||
            fail 'Unexpected firewall login directory permissions.'
        fi
        if [ -e "$job" ]; then
          [ -f "$job" ] && [ "$(stat -f '%u:%Lp' "$job")" = '0:644' ] ||
            fail 'Unexpected firewall login file permissions.'
          existing=$(plutil -extract ProgramArguments.2 raw -o - "$job")
          [ "$existing" = \(quote(String(userID))) ] || fail 'Firewall startup belongs to another macOS account.'
        fi
        """

        if !enabled {
            try runAsAdministrator(preflight + "\n" + """
            if launchctl print "$service" >/dev/null 2>&1; then launchctl bootout "$service"; fi
            rm -f "$job" "$helper" \(quote(PacketFirewallLogin.sessionURL.path))
            rmdir "$directory" 2>/dev/null || true
            """)
            return
        }

        let job = try PropertyListSerialization.data(fromPropertyList: PacketFirewallLogin.job(for: userID),
                                                     format: .xml, options: 0)
        let plist = quote(String(decoding: job, as: UTF8.self))
        try runAsAdministrator(preflight + "\n" + """
        if [ -f "$job" ] && launchctl print "$service" >/dev/null 2>&1; then exit 0; fi
        if [ ! -d "$directory" ]; then mkdir -m 700 "$directory"; fi
        \(try stageHelper(in: "$directory"))
        mv -f "$staged" "$helper"
        job_stage=$(mktemp "$directory/job.XXXXXX")
        trap 'rm -f "$staged" "$job_stage"' EXIT
        printf '%s' \(plist) >"$job_stage"
        chown root:wheel "$job_stage"
        chmod 644 "$job_stage"
        plutil -lint "$job_stage" >/dev/null
        mv -f "$job_stage" "$job"
        if ! launchctl bootstrap system "$job"; then
          rm -f "$job" "$helper"
          rmdir "$directory" 2>/dev/null || true
          fail 'macOS could not register firewall startup.'
        fi
        """)
    }

    private static func stageHelper(in directory: String) throws -> String {
        guard let helper = Bundle.main.url(forAuxiliaryExecutable: "AntiClaudeFirewall") else {
            throw CommandError.missingHelper
        }
        let digest = SHA256.hash(data: try Data(contentsOf: helper)).map { String(format: "%02x", $0) }.joined()
        return """
        source=\(quote(helper.path))
        expected=\(quote(digest))
        staged=$(mktemp "\(directory)/helper.XXXXXX")
        trap 'rm -f "$staged"' EXIT
        install -o root -g wheel -m 700 "$source" "$staged"
        actual=$(shasum -a 256 "$staged" | awk '{print $1}')
        [ "$actual" = "$expected" ] || fail 'The firewall helper changed before installation.'
        codesign --verify --strict "$staged"
        """
    }

    private static func runAsAdministrator(_ script: String) throws {
        let command = Process()
        command.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        command.arguments = ["-e", "on run argv",
                             "-e", "do shell script (item 1 of argv) with administrator privileges",
                             "-e", "end run", "--", script]
        let output = Pipe()
        command.standardOutput = output
        command.standardError = output
        try command.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        command.waitUntilExit()
        guard command.terminationStatus == 0 else {
            let message = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if message.contains("(-128)") { throw CancellationError() }
            let detail = message.components(separatedBy: "execution error: ").last ?? message
            throw CommandError.commandFailed(detail.isEmpty ? "macOS could not update the firewall." : detail)
        }
    }

    private static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static let environment = #"""
    set -eu
    export LC_ALL=C
    PATH=/usr/bin:/bin:/usr/sbin:/sbin
    umask 077
    fail() { printf '%s\n' "$*" >&2; exit 1; }
    """#
}
