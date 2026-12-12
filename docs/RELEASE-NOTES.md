# Anti-Claude 0.2.0 — Developer Preview 1

This release introduces a native, anchored menu bar popover and automatic VPN detection with human-readable service names.

**This preview does not block traffic.** It detects VPN connectivity and previews the interface. No network extension or login item is installed by the preview.

## Highlights

- Automatic detection of connected macOS VPN services; no adapter picker or IP addresses in the main interface.
- VPN details open in a standard native menu, keeping the main panel at its existing size and avoiding the collapsible-list shadow issue.
- A visible Start at login switch with its preview limitation clearly explained.
- Original application icon, optimized application bundle, disk image, ZIP, and SHA-256 checksums.
- Public security, privacy, contribution, and development documentation.

## Downloads

| Asset | Purpose |
| --- | --- |
| `AntiClaude-0.2.0-preview.1-macos-arm64.dmg` | Disk image with the preview app, Applications shortcut, and release guide |
| `AntiClaude-0.2.0-preview.1-macos-arm64.zip` | Preview application archive |
| `SHA256SUMS.txt` | SHA-256 checksums for the release archives |

Requires an Apple silicon Mac running macOS 14 or later. The preview is ad hoc signed and is **not Developer ID signed or notarized**; macOS may prevent it from opening. Source builds are supported. There is no Intel download in this release.

## Enforcement status

The repository includes an experimental network extension and browser companion. A usable enforcement release still requires Apple signing/provisioning, macOS approval, and system-level leak testing. The browser companion requires that enforcement build and its native messaging host.

The experimental policy also guards all traffic from recognized browsers. Its scope and limitations are documented in [the development guide](https://github.com/orpheus-ui/anti-claude/blob/main/docs/DEVELOPMENT.md).

## Privacy and validation

Publishable source and unpacked app contents are checked for common credential patterns, private configuration files, and local identity/path markers. Release executables have debug metadata and local runtime search paths removed. These checks do not constitute a complete security audit.

The release is validated with Swift policy/state tests, browser companion tests, native-message framing checks, and project metadata checks. See [the changelog](https://github.com/orpheus-ui/anti-claude/blob/main/CHANGELOG.md) for the complete change list.
