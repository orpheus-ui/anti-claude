<p align="center"><img src="Assets/mark.svg" width="104" alt="Anti-Claude app icon"></p>

<h1 align="center">Anti-Claude</h1>
<p align="center">A native macOS menu bar utility for VPN-aware Claude access.</p>
<p align="center">
  <a href="https://github.com/orpheus-ui/anti-claude/releases"><img alt="Release" src="https://img.shields.io/github/v/release/orpheus-ui/anti-claude?include_prereleases&color=c78d62"></a>
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-353b35">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-e89562">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-353b35"></a>
</p>

> **Claude firewall for macOS.** Anti-Claude restricts Anthropic’s published Claude addresses to verified VPN tunnels. Enable it with administrator approval and it follows VPN changes. You can also opt in to start the firewall when you sign in.

## Download

Download the Apple silicon app from [GitHub Releases](https://github.com/orpheus-ui/anti-claude/releases). Both the disk image and application ZIP come with SHA-256 checksums. The same build is available from source.

- **System:** Apple silicon Mac, macOS 14 or later.
- **Distribution:** ad hoc signed; not Developer ID signed or notarized. macOS may prevent it from opening. Building from source is supported.
- **Installation:** copy **AntiClaude.app** to Applications, then open it. Use its shield icon in the menu bar.
- **Removal:** turn off **Start firewall at login** in Settings if enabled, then select **Turn off…** on the main panel. Quit and delete the app.

The downloadable app targets Apple silicon. The Network Extension is available as a development build.

## Features

- Automatically identifies connected macOS VPN services and displays their configured names.
- Handles connection changes without exposing network interface names or IP addresses.
- Uses a native popover anchored to the menu bar icon; clicking outside closes it.
- Shows configured VPNs and their connection status on a dedicated page in the menu bar panel.
- **Settings → Start firewall at login** optionally enables the firewall when your macOS account signs in.
- Shows VPN connectivity and firewall status separately. Use **Enable firewall** to follow VPN changes automatically. [Firewall setup and scope](docs/DEVELOPMENT.md#packet-filter-firewall)
- Offers an experimental [Claude Desktop launch timezone](docs/DESKTOP-TIMEZONE.md), including Canadian city presets. It requires a fresh launch through Anti-Claude and does not change the Mac timezone or geographical location.
- Includes opt-in **Match with VPN** timezone estimation using the verified tunnel's public exit IP, independent of the VPN brand. Unverifiable or ambiguous VPN paths require a manual choice; compatibility with every provider is not yet established.
- Downloads, verifies, and installs updates from the app. Use **Settings → Check for Updates…** or enable automatic checks. The app asks before installing and relaunches when the update is ready.

Connect your VPN as usual and open Anti-Claude. There is no provider setup or adapter picker. Anti-Claude supports VPNs that macOS reports as connected services with a verifiable tunnel. If your VPN client offers a choice between a system VPN tunnel and a proxy-only mode, use the VPN tunnel. The menu shows when macOS reports a connection whose tunnel Anti-Claude could not verify. See [VPN troubleshooting](docs/DEVELOPMENT.md#vpn-troubleshooting).

## Enforcement development

The repository contains a socket filter, packet filter, native messaging helper, and browser warning page companion. These require a separately signed and approved system extension. They have not completed live integration validation.

The current experimental policy targets Claude Desktop, identifiable Claude domains, and Anthropic's bundled core IP ranges. Shared destination addresses can still affect unrelated traffic. See the [implementation status](docs/IMPLEMENTATION-STATUS.md) for a summary of what was built, local test results, and the remaining work.

See the [development guide](docs/DEVELOPMENT.md) for architecture, signing, browser integration, scope limitations, and the validation checklist. See [SECURITY.md](SECURITY.md) for the security model and [PRIVACY.md](docs/PRIVACY.md) for local data handling.

The [mitmproxy backend assessment](docs/MITMPROXY-ASSESSMENT.md) records encrypted passthrough tests and why the evaluated redirector cannot currently provide standalone enforcement.

## Build

Requires macOS 14+, Swift 6 / Xcode 16+, Python 3, and Node.js for browser tests. No third-party Swift or JavaScript packages are required.

```sh
git clone https://github.com/orpheus-ui/anti-claude.git
cd anti-claude
zsh Scripts/check.sh
zsh Scripts/build-app.sh
open build/AntiClaude.app
```

To produce a release ZIP, disk image, and signed update feed, follow the [release packaging steps](docs/DEVELOPMENT.md#package-an-update).

Signing information belongs in the ignored file `Configuration/Local.xcconfig`. Never commit signing certificates, provisioning profiles, credentials, local build logs, or screenshots containing personal information.

## Project

[Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Privacy](docs/PRIVACY.md) · [Development](docs/DEVELOPMENT.md)

Anti-Claude is an independent community project. It is not affiliated with or endorsed by Anthropic or any VPN provider.

## License

[MIT](LICENSE).
