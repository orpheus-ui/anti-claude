<p align="center"><img src="Assets/mark.svg" width="104" alt="Anti-Claude app icon"></p>

<h1 align="center">Anti-Claude</h1>
<p align="center">A native macOS menu bar utility for VPN-aware Claude access.</p>
<p align="center">
  <a href="https://github.com/orpheus-ui/anti-claude/releases"><img alt="Release" src="https://img.shields.io/github/v/release/orpheus-ui/anti-claude?include_prereleases&color=c78d62"></a>
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-353b35">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-e89562">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-353b35"></a>
</p>

> **Developer preview — no traffic blocking.** The download detects connected VPNs and previews the menu bar interface. It does not install a network filter, block Claude, or provide leak protection. The enforcement implementation is experimental source code and is not included in the preview app.

## Download

No binary release is currently published. Build the Apple silicon preview locally using the commands below. The packaging script can produce a disk image, application ZIP, and SHA-256 checksums for local review.

- **System:** Apple silicon Mac, macOS 14 or later.
- **Distribution:** ad hoc signed; not Developer ID signed or notarized. macOS may prevent it from opening. Building from source is supported.
- **Installation:** copy **AntiClaude-Preview.app** to Applications, then open it. Use its shield icon in the menu bar.
- **Removal:** quit the preview and delete the app. The preview installs no system extension or login item.

Intel downloads and a signed enforcement release are not currently available.

## Current preview

- Automatically identifies connected macOS VPN services and displays their configured names.
- Handles connection changes without exposing network interface names or IP addresses.
- Uses a native popover anchored to the menu bar icon; clicking outside closes it.
- Opens VPN details in a standard native menu without resizing the main panel.
- Clearly separates VPN connectivity from protection status.
- Shows **Start at login** as unavailable in the preview; the installed enforcement build supports it.
- Offers an experimental [Claude Desktop launch timezone](docs/DESKTOP-TIMEZONE.md), including Canadian city presets. It requires a fresh launch through Anti-Claude and does not change the Mac timezone or geographical location.
- Includes opt-in **Match with VPN** timezone estimation using the verified tunnel's public exit IP, independent of the VPN brand. Unverifiable or ambiguous VPN paths require a manual choice; compatibility with every provider is not yet established.
- Checks public GitHub releases with optional automatic checks; updates are never installed automatically.

VPN services must expose readable macOS service and interface metadata. Background virtual interfaces, browser proxies, and installed-but-disconnected VPN applications do not count as connected VPNs. Unrecognized VPNs remain unverified.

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
zsh Scripts/build-preview.sh
open build/AntiClaude-Preview.app
```

To produce release archives:

```sh
zsh Scripts/package-release.sh
```

Signing information belongs in the ignored file `Configuration/Local.xcconfig`. Never commit signing certificates, provisioning profiles, credentials, local build logs, or screenshots containing personal information.

## Project

[Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Privacy](docs/PRIVACY.md) · [Development](docs/DEVELOPMENT.md)

Anti-Claude is an independent community project. It is not affiliated with or endorsed by Anthropic or any VPN provider.

## License

[MIT](LICENSE).
