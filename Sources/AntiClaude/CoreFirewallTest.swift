import Foundation
#if SWIFT_PACKAGE
import GuardCore
#endif

enum CoreFirewallTest {
    enum Mode: Sendable {
        case block, currentVPN, stop
    }

    enum TestError: LocalizedError {
        case noVPN, commandFailed(String)

        var errorDescription: String? {
            switch self {
            case .noVPN: return "Connect a verified macOS VPN before allowing Claude through it."
            case .commandFailed(let message): return message
            }
        }
    }

    /// Authorization is for this one operation. No executable from a writable
    /// directory is run as root, and there is no background privileged service.
    static func apply(_ mode: Mode) throws {
        let snapshot = VPNDetector.capture()
        let tunnels = mode == .currentVPN ? snapshot.trustedTunnels : []
        if mode == .currentVPN && tunnels.isEmpty { throw TestError.noVPN }
        let policy = try CoreFirewallPolicy(verifiedTunnels: tunnels)
        let deny = try CoreFirewallPolicy(verifiedTunnels: [])
        let verification = mode == .currentVPN ? tunnelChecks(snapshot) : ""
        let operation = mode == .stop ? stopScript : applyScript(policy: policy.rules, deny: deny.rules, verification: verification)

        let command = Process()
        command.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        command.arguments = ["-e", "on run argv",
                             "-e", "do shell script (item 1 of argv) with administrator privileges",
                             "-e", "end run", "--", preamble + "\n" + operation]
        let output = Pipe()
        command.standardOutput = output
        command.standardError = output
        try command.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        command.waitUntilExit()
        guard command.terminationStatus == 0 else {
            let message = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if message.contains("(-128)") { throw CancellationError() }
            // Strip AppleScript's source-offset prefix and retain its useful error text.
            let detail = message.components(separatedBy: "execution error: ").last ?? message
            throw TestError.commandFailed(detail.isEmpty ? "macOS could not update the test firewall." : detail)
        }
    }

    private static func tunnelChecks(_ snapshot: VPNDetectionSnapshot) -> String {
        let checks = snapshot.trustedTunnels.map { tunnel in
            let serviceIDs = snapshot.connectedServices.filter { $0.tunnels.contains(tunnel) }.map(\.id)
            let checks = serviceIDs.map { id in
                """
                verify_tunnel \(quote(id)) \(quote(tunnel.name)) \(tunnel.index) \(tunnel.addresses.map(quote).joined(separator: " "))
                """
            }
            return """
            { \(checks.joined(separator: " || ")); } || fail 'The verified VPN tunnel changed. The default block is active.'
            """
        }
        return checks.joined(separator: "\n")
    }

    private static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static let preamble = #"""
    set -eu
    export LC_ALL=C
    PATH=/usr/bin:/bin:/usr/sbin:/sbin
    umask 077
    anchor=com.apple/000.anti-claude-core
    runtime=/var/run/io.github.anticlaude.pf-test
    token_file="$runtime/token"

    fail() { printf '%s\n' "$*" >&2; exit 1; }
    if [ ! -d "$runtime" ]; then
      mkdir -m 700 "$runtime" || fail 'Could not create the firewall test directory.'
    fi
    [ ! -L "$runtime" ] && [ "$(stat -f '%u:%Lp' "$runtime")" = 0:700 ] ||
      fail 'Unexpected firewall test directory permissions.'
    mkdir "$runtime/lock" || fail 'A firewall test operation is already running.'
    trap 'rmdir "$runtime/lock"' EXIT

    pf_enabled() { pfctl -s info 2>/dev/null | grep -q '^Status: Enabled'; }
    test_token() {
      [ -f "$token_file" ] && [ ! -L "$token_file" ] || return 1
      token=$(cat "$token_file")
      case "$token" in ''|*[!0-9]*) return 1 ;; esac
    }
    own_anchor() {
      rules=$(pfctl -a "$anchor" -s rules 2>/dev/null) || return 1
      [ -z "$rules" ] && return 0
      # The earlier manual test used these same rules. Reject other anchor contents.
      test "$(printf '%s\n' "$rules" | grep -Ec '^block drop quick inet6? from (any to <ac_core_v[46]>|<ac_core_v[46]> to any) label "ac-core-(src|dst)-v[46]"$')" -eq 4 &&
      ! printf '%s\n' "$rules" | grep -Evq '^(block drop quick inet6? .* label "ac-core-(src|dst)-v[46]"|pass quick on (utun|tun|ppp|ipsec)[0-9]+ inet6? .* no state)$'
    }
    load_policy() { printf '%s' "$1" | pfctl -a "$anchor" -f - >/dev/null 2>&1; }

    verify_tunnel() {
      id=$1 name=$2 index=$3
      shift 3
      status=$(scutil --nc status "$id" | head -1)
      [ "$status" = Connected ] || return 1
      ifconfig -v "$name" | head -1 | grep -Eq "(^|[[:space:]])index:? $index([[:space:]]|$)" || return 1
      metadata=$(printf 'show State:/Network/Service/%s/IPv4\nshow State:/Network/Service/%s/IPv6\n' "$id" "$id" | scutil)
      printf '%s\n' "$metadata" | grep -Fxq "  InterfaceName : $name" || return 1
      interface=$(ifconfig "$name" | awk '$1 == "inet" || $1 == "inet6" { print $2 }')
      for address in "$@"; do
        printf '%s\n' "$interface" | grep -Fxq "$address" || return 1
      done
    }
    """#

    private static func applyScript(policy: String, deny: String, verification: String) -> String {
        let resetStates = ClaudeIPRanges.bundled.networks.map { network in
            let any = network.isIPv6 ? "::/0" : "0.0.0.0/0"
            return """
            pfctl -k \(quote(network.notation)) >/dev/null 2>&1 &&
              pfctl -k \(quote(any)) -k \(quote(network.notation)) >/dev/null 2>&1 ||
              fail 'Could not clear existing Claude endpoint states.'
            """
        }.joined(separator: "\n")
        return #"""
        expected=$(printf '%s\n' 'scrub-anchor "com.apple/*" all fragment reassemble' 'anchor "com.apple/*" all')
        [ "$(pfctl -s rules 2>/dev/null)" = "$expected" ] ||
          fail 'The active macOS PF ruleset differs from the test baseline. No rules changed.'
        own_anchor || fail 'The test anchor contains unexpected rules. No rules changed.'
        """# + "\n" + """
        printf '%s' \(quote(policy)) | pfctl -n -p /dev/null -a "$anchor" -f - >/dev/null 2>&1 ||
          fail 'macOS rejected the test firewall rules.'
        load_policy \(quote(deny)) || fail 'Could not load the default Claude endpoint block.'
        if ! test_token || ! pf_enabled; then
          enable_output=$(pfctl -E 2>&1) || fail 'Could not enable the packet filter.'
          token=$(printf '%s\\n' "$enable_output" | awk '$1 == "Token" && $2 == ":" { print $3 }')
          case "$token" in ''|*[!0-9]*) fail 'PF did not return an enable reference.' ;; esac
          printf '%s\\n' "$token" >"$runtime/token.new"
          mv -f "$runtime/token.new" "$token_file"
        fi
        \(resetStates)
        \(verification)
        load_policy \(quote(policy)) || fail 'Could not update the rules. The default block is active.'
        pf_enabled && own_anchor || fail 'Could not verify the loaded firewall rules.'
        """
    }

    private static let stopScript = #"""
    test_token || fail 'There is no app-managed blocking test to stop.'
    own_anchor || fail 'The test anchor contains unexpected rules. No rules changed.'
    load_policy '' || fail 'Could not remove the test firewall rules.'
    if pf_enabled; then
      pfctl -X "$token" >/dev/null 2>&1 || fail 'Test rules were removed, but the PF enable reference could not be released.'
    fi
    rm -f "$token_file"
    """#
}
