# Contributing

Contributions are welcome through issues and pull requests. Read the release limitations in the README before proposing changes to enforcement behavior.

## Development

1. Fork the repository and create a branch.
2. Make a focused change with a clear explanation of its user-visible behavior.
3. Run `zsh Scripts/check.sh`.
4. For UI changes, check light/dark appearance, opening/closing the VPN details menu, and dismissal by clicking outside.
5. For filtering changes, describe both automated coverage and any real-system validation performed. Unit tests alone do not establish leak prevention.

Keep changes compatible with macOS 14 or later unless a minimum-version change is discussed explicitly. Regenerate the Xcode project with `python3 Scripts/generate-project.py` when adding Swift source files.

## Privacy and diagnostics

Use synthetic fixtures and documentation-reserved addresses. Do not submit passwords, API keys, tokens, certificates, personal email addresses, VPN endpoints, device identifiers, browsing history, screenshots of private desktops, or unredacted system logs.

Signing and provisioning configuration must remain local. Do not commit generated build directories, archives, developer profiles, or user-specific IDE files.

## Security reports

Follow [SECURITY.md](SECURITY.md). Do not include sensitive vulnerability details or real credentials in public issues.

## License

By contributing, you agree that your contributions are available under the repository's MIT license.
