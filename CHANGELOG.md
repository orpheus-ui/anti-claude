# Changelog

All notable changes are documented here. Preview releases are not production security tools.

## [0.2.0-preview.1] - 2026-12-12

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

[0.2.0-preview.1]: https://github.com/orpheus-ui/anti-claude/releases/tag/v0.2.0-preview.1
