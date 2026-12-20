<p align="center"><img src="Assets/mark.svg" width="104" alt="Anti-Claude app icon"></p>

<p align="center">A macOS menu bar firewall that keeps connections to Anthropic’s published IP ranges on your VPN.</p>
<p align="center">
  <a href="https://github.com/orpheus-ui/anti-claude/releases/latest"><img alt="Latest stable release" src="https://img.shields.io/github/v/release/orpheus-ui/anti-claude?color=c78d62"></a>
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-353b35">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple_silicon-arm64-353b35">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-353b35"></a>
</p>

[**Download the latest stable release**](https://github.com/orpheus-ui/anti-claude/releases/latest) · [Changelog](CHANGELOG.md) · [Build from source](#build-from-source)

Enable the firewall once and keep using your usual VPN app. If your VPN disconnects, Anti-Claude blocks connections to the covered addresses. When it verifies a tunnel again, it automatically allows those connections through the tunnel. You can switch networks or reconnect without picking an adapter or rewriting firewall rules.

## Get started

You’ll need an Apple silicon Mac running macOS 14 or later, a VPN client that exposes a macOS tunnel, and administrator approval to enable the firewall.

1. Download the `.dmg` from [GitHub Releases](https://github.com/orpheus-ui/anti-claude/releases/latest). A ZIP and SHA-256 checksums for both downloads are also available.
2. Copy **AntiClaude.app** to **Applications** and open it. The app is ad hoc signed and ships without Apple notarization, so macOS may prevent it from opening. You can also [build it locally](#build-from-source).
3. Click the shield in the menu bar, choose **Enable firewall**, and approve the macOS prompt.
4. Connect your VPN. Check both the VPN and firewall status in the shield menu, then start a fresh Claude connection.

You can enable the firewall before connecting. Covered addresses stay blocked while Anti-Claude waits for a verified tunnel.

## What the firewall covers

Anti-Claude uses macOS Packet Filter (PF) to restrict traffic by destination IP address across the Mac. The same rules apply to Claude Desktop, Claude Code, browsers, and other apps connecting to Anthropic’s published IPv4 and IPv6 ranges.

**Coverage ends at the published ranges.** Sign-in pages, CDNs, plugins, proxies, and third-party providers may use other addresses. Unrelated services sharing a covered address can also be affected. With split tunneling, a covered connection routed outside the VPN is blocked. Anti-Claude leaves routing to your VPN client.

In **Settings**, use **Check source** to check Anthropic’s address list over a verified VPN, or enable **Automatic Claude IP source checks**. If a check fails, Anti-Claude keeps the last valid list.

## Everyday use

The shield menu shows the installed version beside **Anti-Claude**. Open **Settings** to see the build number above the update controls.

| What happens | What to expect |
| --- | --- |
| Your VPN reconnects or changes address | The firewall updates its rules automatically. |
| You quit Anti-Claude | The firewall helper keeps running until you turn it off or restart the Mac. |
| You restart your Mac | The current rules clear. Enable **Settings → Start firewall at login** to start protection when you sign in. This is off by default and requires administrator approval. |
| You want to stop the firewall | Choose **Turn off… → Turn off** and approve the macOS prompt. The login setting is separate. |
| You want to update | Choose **Settings → Check for Updates…** or enable automatic checks. Once you approve installation, the release app verifies the signed update, installs it, and relaunches. |

To uninstall, disable **Start firewall at login** first, turn off the active firewall, then quit and delete **AntiClaude.app**.

### If Claude stays blocked

- **VPN connected but unverified** — Open the VPN list in the shield menu. Anti-Claude needs a connected macOS VPN service with a live tunnel and a usable address. Choose tunnel mode if your client also offers a proxy-only mode.
- **VPN verified but firewall still blocking** — Choose **Retry** if available to refresh the firewall helper, especially after an update. Then try a new connection.
- **Firewall won’t start** — A custom PF configuration can prevent setup. See [VPN troubleshooting](docs/DEVELOPMENT.md#vpn-troubleshooting) and [firewall setup](docs/DEVELOPMENT.md#packet-filter-firewall).

## Desktop timezone and privacy

Under **Desktop timezone**, search for a city or timezone, use your Mac’s timezone, or opt in to **Match with VPN**. Matching estimates the timezone from your VPN exit IP. Cloudflare DNS and ipapi.is receive that IP during the lookup. Choose a manual timezone or **Use Mac timezone** to stop matching.

Fully quit Claude Desktop, connect your VPN, and enable the firewall. Choose **Open Claude Desktop** from the shield menu to request the selected timezone for that launch. Your Mac’s timezone stays unchanged. If matching fails, choose a timezone manually or retry. See the [timezone guide](docs/DESKTOP-TIMEZONE.md) for compatibility details.

Anti-Claude reads VPN status locally. It collects no analytics and does not inspect conversations. The firewall helper makes no network requests. See [Privacy](docs/PRIVACY.md) for what the app stores and which services receive timezone, address list, and update requests.

## Build from source

Use macOS 14 or later with Xcode 16 or later and Swift 6. The checks also require Python 3 and Node.js.

```sh
git clone https://github.com/orpheus-ui/anti-claude.git
cd anti-claude
zsh Scripts/check.sh
zsh Scripts/build-app.sh
open build/AntiClaude.app
```

Local builds link to GitHub releases for updates. See [release packaging](docs/DEVELOPMENT.md#package-an-update) to build the disk image, ZIP, and signed update feed.

The separate Network Extension and browser companion are experimental. They require a signed, approved extension and further integration testing. The stable firewall works without either component.

[Development guide](docs/DEVELOPMENT.md) · [Contributing](CONTRIBUTING.md) · [Security and vulnerability reporting](SECURITY.md) · [MIT license](LICENSE)

Anti-Claude is an independent community project with no affiliation with or endorsement from Anthropic or any VPN provider.
