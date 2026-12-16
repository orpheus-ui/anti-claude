# Anti-Claude 0.2.1

Anti-Claude restricts Anthropic’s published Claude addresses to verified VPN tunnels using macOS Packet Filter. The menu bar panel shows your VPN connection and firewall state separately. An optional setting can start the firewall when you sign in.

## Start using Anti-Claude

1. Open **Anti-Claude** and click the shield in the menu bar.
2. Select **Enable firewall** and approve the macOS administrator prompt. The firewall follows VPN changes automatically. It blocks the published addresses when no VPN can be verified.
3. To start it at macOS sign-in, turn on **Settings → Start firewall at login** and approve the administrator prompt.
4. Choose **Turn off…** to stop the current session. Turn off the login setting separately to stop future automatic starts.

Use **Settings → Check for Updates…** to download and install future releases inside the app.

The published addresses cover the main Claude API, Console, and claude.ai endpoints. Sign-in services, CDNs, plugins, proxies, and other auxiliary services can use separate addresses. [Anthropic’s published addresses](https://platform.claude.com/docs/en/api/ip-addresses#inbound-ip-addresses)

## Downloads

| Asset | Purpose |
| --- | --- |
| `AntiClaude-0.2.1-macos-arm64.dmg` | Disk image with the app and quick-start guide |
| `AntiClaude-0.2.1-macos-arm64.zip` | Application archive |
| `SHA256SUMS.txt` | SHA-256 checksums for both archives |

Requires macOS 14 or later on Apple silicon. The app uses an ad hoc signature and ships without notarization. It can also be built from source.

## Validation

Automated checks cover VPN detection, packet rules, socket binding, browser behavior, and native messaging. Live testing with ExpressVPN confirmed that the firewall automatically blocked the published endpoints after disconnecting and restored the tunnel exception after reconnecting.
