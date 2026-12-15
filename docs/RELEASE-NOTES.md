# Anti-Claude 0.2.0 Developer Preview 2

This Apple silicon preview adds a local blocking test for Anthropic’s published Claude IP ranges. It uses macOS Packet Filter and needs administrator approval. It works without an Apple Developer account.

## Try the blocking test

1. Open **Anti-Claude Preview** and click its shield icon in the menu bar.
2. Choose **Block now** and try a fresh Claude connection. The test blocks the published ranges even while a VPN is connected.
3. Choose **Use current VPN** to allow those ranges on the verified tunnel. Repeat this step after a VPN reconnect.
4. Choose **Stop test** to remove the rules. The rules also clear when the Mac reboots.

The rules cover the main Claude API, Console, and claude.ai addresses. Sign-in services, CDNs, plugins, proxies, and other auxiliary destinations can use separate addresses. [Anthropic’s published ranges](https://platform.claude.com/docs/en/api/ip-addresses#inbound-ip-addresses) · [Local blocking test guide](https://github.com/orpheus-ui/anti-claude/blob/v0.2.0-preview.2/docs/DEVELOPMENT.md#local-blocking-test-without-developer-signing)

## Other changes

- Automatic VPN detection uses macOS tunnel information and has no provider picker.
- The menu bar panel keeps a fixed size when changing pages. The timezone picker supports region browsing, city search, and opt-in VPN matching.
- The separate experimental Network Extension recognizes the native Claude Code CLI.

## Downloads

| Asset | Purpose |
| --- | --- |
| `AntiClaude-0.2.0-preview.2-macos-arm64.dmg` | Disk image with the app and quick-start guide |
| `AntiClaude-0.2.0-preview.2-macos-arm64.zip` | Application archive |
| `SHA256SUMS.txt` | SHA-256 checksums for both archives |

Requires macOS 14 or later on Apple silicon. The preview uses an ad hoc signature and ships without notarization. You can also build it from the tagged source.

## Validation

The automated suite covers policy, VPN and socket binding, browser behavior, and native messaging. The live IPv4 test confirmed that Packet Filter dropped an HTTPS connection to the Claude API in **Block now** mode, and that the API responded through a verified VPN in **Use current VPN** mode. An unrelated HTTPS request succeeded during blocking. [Implementation status](https://github.com/orpheus-ui/anti-claude/blob/v0.2.0-preview.2/docs/IMPLEMENTATION-STATUS.md)
