# Changelog

All notable changes are documented here.

## 0.2.4

- Build 10 shows the installed version in the shield menu and the build number in Settings.
- Open Claude Desktop from the menu bar with a manual timezone or a fresh VPN timezone estimate in the packaged app.
- Check firewall readiness and VPN availability again before launching.

## 0.2.3

- Keep firewall and VPN timezone confirmations inside the menu-bar panel so their buttons stay interactive.

## 0.2.2

- Restore VPN tunnel verification for ExpressVPN 13.0.8 using macOS connection status.
- Offer **Retry** when a VPN is verified and the firewall is still blocking traffic, so the active helper can be refreshed after an update.

## 0.2.1

- Add opt-in **Start firewall at login** for the Packet Filter build.
- Download, verify, and install signed updates from Settings, with automatic relaunch.

## 0.2.0 (local build)

- Automatically update firewall rules after VPN disconnects and reconnects for the current boot.
- Show connection status first and consolidate firewall controls under **Enable firewall** and **Turn off…**.

## 0.2.0-preview.2 - 2026-12-16

- Add an experimental Claude Desktop timezone selector with Canadian presets and other IANA regions, applied only to a fresh launch through the app.
- Add opt-in **Match with VPN** using provider-independent, strictly VPN-bound IP geolocation with explicit service disclosure, IPv4/IPv6 interface checks, and no silent timezone or direct-network fallback.
- Add a Desktop launch action gated on a verified VPN and active traffic protection.
- Check Anthropic's public IPv4 and IPv6 ranges over a verified VPN and retain the last valid data if the check fails.
- Add a local Packet Filter test for Anthropic’s published IP ranges, with controls to block, allow the current VPN, or stop the test.
- Make the timezone browser searchable and keep the menu bar panel the same size across pages.
- Scope the experimental Network Extension to identifiable Claude traffic, including the native Claude Code CLI.
- Check public GitHub releases with optional automatic checks and a link to a validated release page.
- Document mitmproxy's encrypted passthrough experiment and the reasons it is insufficient as a standalone enforcement backend.
- Packet Filter coverage is limited to published ranges. Refresh the tunnel exception after a VPN reconnect.

## 0.2.0-preview.1 (unpublished) - 2026-12-12

### Added

- Automatic detection of connected macOS VPN services with readable provider/service names.
- Detection of reconnects and multiple active VPN services without manual adapter selection.
- A visible Start at login control with an explanation of its preview limitation.
- Original app artwork, an optimized Apple silicon preview bundle, disk image, application ZIP, and SHA-256 checksums.
- Public development, privacy, contribution, and security documentation.
- Automated source, policy, browser, native messaging, and publication privacy checks.

### Fixed

- Removed the secondary window and kept a single system-managed menu bar popover.
- Move VPN details to a standard native menu so the main panel does not resize when the list opens or closes.
- Reject background interfaces, missing VPN metadata, disconnected services, stale status, and inconsistent filter health.
- Stop displaying an indefinite checking state when a filter is unavailable.
- Prevent the preview from implying that network protection is active.

### Release limitations

- The preview detects VPN state and displays the interface; it does **not block network traffic**.
- The preview is ad hoc signed and is not notarized. No Intel download is included.
- Network enforcement remains experimental source code requiring signing, user approval, and live integration validation.
- The browser companion requires the enforcement build and a registered native messaging host.
