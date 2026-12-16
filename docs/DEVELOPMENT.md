# Development guide

A small, open-source macOS menu bar app that automatically detects connected VPNs and requires Claude Desktop and browser connections to use one. Includes a browser companion that displays a local warning page when Claude is blocked.

**The packaged app uses macOS Packet Filter for Anthropic’s published IP ranges.** The separate Network Extension requires Apple signing, provisioning, user approval, and system integration testing before distribution.

## Current behavior

- **VPN detection is provider-independent.** Connect through your usual client. The app displays the macOS service name and follows reconnections automatically.
- Detection uses public SystemConfiguration APIs. An enabled VPN service in the active macOS network location must report connected and identify a live tunnel with a usable address. If macOS supplies addresses for the service, at least one must match the interface for the same IP family. Background adapters with only link-local addresses do not qualify. Browser and system proxies do not qualify.
- The filter refreshes connection status every half second and accepts each connected service's current interface/index. Reconnection and multiple connected VPNs are handled without changing saved configuration. Detection older than two seconds is discarded by the filter.
- The enforcement build drops guarded connections when it cannot verify a tunnel or both filters are still starting. VPN and proxy clients that do not expose a readable macOS service and tunnel remain unverified.
- Provider names come from macOS service metadata. No guesses from installed app names, public-IP lookups, traffic probes, or undocumented VPN status values are used. This identifies the local service; it is not cryptographic verification of the remote VPN provider.
- Claude Desktop and its helpers are recognized by signing identifier. Known Claude/Anthropic domains are guarded when the OS supplies hostname metadata.
- Browser and unattributed flows are guarded when the destination matches a Claude hostname or bundled core IP range. Missing hostnames and reused connections still limit coverage for destinations outside those ranges.
- Localhost connections from guarded apps are dropped, including local proxy connections. A browser or system proxy does not qualify as a VPN.
- The packet provider checks the actual ingress/egress interface for learned guarded addresses in both directions. Closing the menu bar app leaves the system extension running.
- The browser companion redirects Claude main-frame navigation to its bundled warning page. It reads live filter readiness through a read-only native messaging helper. No TLS interception or root certificate is involved.

## VPN troubleshooting

Use the VPN client's system VPN or tunnel mode if it offers one. Confirm that macOS shows the VPN connected. If Anti-Claude shows **Tunnel could not be verified**, run the detector from the repository while the issue is happening:

```sh
swift run VPNDiagnostic
```

The diagnostic uses the same detector as the app. Its output includes configured service names, connection states, and whether each tunnel was verified. It omits IP addresses, interface names, and service IDs. Review the names before sharing the output in a bug report, and include the macOS version, VPN app version, protocol or mode, and whether split tunneling is enabled.

## Build and check

Requirements: macOS 14+, Swift 6 / Xcode 16+ for Swift Testing, Python 3, and Node.js for browser tests. No third-party Swift or JavaScript packages are required.

```sh
zsh Scripts/check.sh
```

The script keeps compiler caches inside `.build`. It checks Swift policy, browser navigation behavior, native-message framing, and project metadata. Build and open the menu bar app:

```sh
zsh Scripts/build-app.sh
open build/AntiClaude.app
```

The packaged app uses Packet Filter. The separate Network Extension build uses live extension health to show its firewall status.

## Packet Filter firewall

Open the shield menu and select **Enable firewall**, then approve the macOS administrator prompt. The firewall blocks Anthropic’s published addresses until it verifies a VPN tunnel. It updates the exceptions automatically when the VPN disconnects, reconnects, or changes address.

Try a fresh Claude connection in the Desktop app, browser, or CLI. CDN, sign-in, plugin, proxy, and other auxiliary destinations can use addresses outside the published ranges.

The helper runs as a macOS launchd service for the current boot. It verifies the VPN using macOS service and interface data and keeps the default block on ordinary interfaces. The administrator-approved setup copies the packaged helper into a root-owned runtime directory. The service continues while the menu bar app is closed. **Turn off…** stops the service, removes its rules, and releases its PF enable reference. Restarting the Mac turns the current rules off. A custom PF ruleset can prevent the firewall from starting.

**Settings → Start firewall at login** is off by default. Enabling it requires administrator approval and installs a separate root-owned launch daemon and helper under `/Library`. The helper starts the firewall for the opted-in local account when that account becomes the active macOS console user. It can also start it immediately for the current sign-in. Turn off the setting to remove the login service and its installed helper. The current firewall session can be stopped separately from the main panel.

## Package an update

Release builds embed Sparkle and the public Ed25519 key used to verify the GitHub appcast and ZIP. The current public releases predate this updater, so installing the first updater-enabled release is a one-time manual upgrade.

The release signing key is stored in the release Mac’s login Keychain under Sparkle’s `anti-claude-releases` account. Back up the private key securely and reuse it for subsequent releases. The public key is pinned in `Configuration/SparklePublicKey.txt`.

For each release, update `Configuration/Version.txt` and increase `Configuration/BuildNumber.txt`. Build the release with the existing signing key:

```sh
zsh Scripts/package-release.sh
```

Attach the ZIP, DMG, `SHA256SUMS.txt`, and `appcast.xml` from `dist` to the same GitHub release tagged `v<version>`. Publish it as the latest stable release so the appcast URL resolves to that release. Upload the ZIP and appcast exactly as generated. A signing runner can use an exported copy of the same private key through `SPARKLE_SIGNING_KEY_FILE`.

Ordinary source builds and the Network Extension development build show the GitHub release link. An in-app update replaces the app bundle. If a release changes the root-owned login helper, toggle **Start firewall at login** off and on to install the updated helper with administrator approval.

## Install a signed development build

1. Install full Xcode and select it with `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.
2. Copy `Configuration/Local.xcconfig.example` to `Configuration/Local.xcconfig`, then set your Apple Developer team ID. The local configuration is git-ignored.
3. Open `AntiClaude.xcodeproj`. Use the **AntiClaude** scheme. Enable the appropriate Network Extension capability and provision the app and system extension with the content-filter system-extension entitlement. A paid Apple Developer membership/signing setup is generally needed for a distributable Developer ID build.
4. Build the app. The project embeds `AntiClaudeFilter.systemextension` and `GuardBridge`. Install `AntiClaude.app` in `/Applications` before activation.
5. Connect a registered macOS VPN. Anti-Claude detects it automatically and shows the service name. No interface selection is needed.
6. Click **Enable protection** and approve macOS's system-extension and network-filter prompts.
7. Reopen Claude and all browsers so their connections are created under the filter. Wait for live readiness, then complete the validation below.

Automatic VPN changes do not disable or restart the filter. Previously saved manual interface selections migrate to automatic detection when the updated provider starts. The updated app, extension, and native helper must be deployed together; health responses from the old provider are rejected rather than displayed as working automatic protection.

The Xcode project is checked in. Regenerate it after adding Swift files:

```sh
python3 Scripts/generate-project.py
```

## Browser warning page

Chromium browsers:

1. Load `BrowserExtension` as an unpacked extension from the browser's Extensions page in developer mode.
2. Copy its extension ID and register the native host for your browser:

```sh
python3 Scripts/install-browser-host.py --browser chrome --extension-id YOUR_EXTENSION_ID
```

Supported registration targets: `chrome`, `brave`, `edge`, `chromium`, `firefox`. `--app` selects an app path other than `/Applications/AntiClaude.app`. Registration writes one user-level native messaging manifest and requires no `sudo`.

Firefox:

```sh
python3 Scripts/package-firefox.py
python3 Scripts/install-browser-host.py --browser firefox
```

Load `build/BrowserExtension-Firefox/manifest.json` as a temporary add-on from `about:debugging`. Permanent Firefox distribution requires Mozilla signing. Browser integration has automated mock tests but still needs actual Chromium/Firefox validation. Safari's warning-page companion needs a separate Safari Web Extension wrapper and is not included yet. The native filter still guards Safari connections.

The warning page offers **Check again** and, when the filter reports readiness, **Continue to Claude**. It validates the stored destination before navigating. Without a working native host, it shows setup guidance and stays blocked. Previously allowed Claude tabs are replaced on navigation errors or the periodic status check (up to about 30 seconds); native filtering handles enforcement independently.

## Architecture

| Component | Role |
| --- | --- |
| `Sources/AntiClaude` | SwiftUI menu bar app, named VPN status, activation, live XPC health, login startup |
| `Sources/GuardCore` | Automatic VPN detection/monitor, app scope, status presentation, IPv4/IPv6 parsing, packet policy |
| `Sources/GuardExtension` | Socket and packet providers in one system extension; read-only health endpoint |
| `Sources/GuardBridge` | Bounded native-messaging request parser and XPC health client |
| `BrowserExtension` | Manifest V3 companion and bundled warning page |

The two providers must share a process and agree on configuration revisions. Until both are ready, guarded flows are dropped. No network payloads, URLs, or conversation contents are logged. The companion temporarily stores a blocked destination in browser session storage to support retry; it is removed when the tab closes and is never sent to the native helper.

Packet rules retain learned addresses for the provider's lifetime. This prevents forgetting an address while a connection is still active, but shared CDN addresses can block unrelated applications too. At the address limit, the data provider rejects guarded flows and existing packet rules stay in place.

## Validation required before release

Unit tests cannot establish the behavior of Apple's filtering stack. Validate a signed build with packet capture on physical interfaces and the detected VPN interfaces:

- VPN disconnected: new Claude Desktop/browser connections fail, and the companion shows the warning page.
- VPN connected: the correct provider name appears automatically; desktop chat, file uploads, web chat, and retries work through its interface; unrelated apps still work.
- VPN split tunneling excludes Claude Desktop, its browser, or the CLI: the excluded client stays blocked even though its VPN service reports connected.
- Drop VPN during an active stream/upload: no guarded traffic falls back to Wi-Fi/Ethernet. Check TCP, UDP/QUIC, IPv4, and IPv6 independently.
- Sleep/wake, Wi-Fi↔Ethernet, reconnect with changed addresses, reused interface names, and app/extension crashes stay safe.
- Confirm both providers share a process and the packet callback observes tunneled packets on the expected interface. Verify ordering of new-flow callbacks and the first outgoing packet, including TCP SYN packets.
- Test OS boot/login ordering and failed/removed/disabled extensions. This MVP makes no verified boot-time or extension-crash fail-closed guarantee.
- Load the real browser extensions, exercise native messaging permissions, destination restore, VPN transitions, service workers, and installed web apps.

This protects recognized apps and identifiable destinations. It is not an adversarial containment system: arbitrary third-party CLI clients, custom browsers, remote proxies, and destinations without attributable metadata can evade scoped identification. Claude Code child processes and arbitrary API clients need additional coverage before claiming support for “every Claude connection.”

## Disable and remove

Use **Disable protection…** in the app to disable the native filter. Remove the browser companion separately if you also want to remove its warning page. Native-host manifests live under `~/Library/Application Support/<browser>/NativeMessagingHosts/io.github.anticlaude.json`; remove the manifest you registered. macOS manages removal/approval of the system extension; keep the app installed while disabling it. Do not delete arbitrary system-extension files manually.

## License

MIT. See `LICENSE`.
