# Anti-Claude 0.2.3

Firewall shutoff and VPN timezone consent now open inside the menu-bar panel. You can confirm or cancel without a separate alert taking focus.

## Update

1. Open the shield menu and choose **Settings → Check for Updates…**.
2. Install the update and let Anti-Claude relaunch.

To stop an active firewall, select **Turn off…**, then **Turn off** and approve the macOS administrator prompt. **Keep on** returns to the overview.

New users can copy the app from the disk image to Applications, then use **Enable firewall** from the shield menu.

## Downloads

| Asset | Purpose |
| --- | --- |
| `AntiClaude-0.2.3-macos-arm64.dmg` | Disk image with the app and quick-start guide |
| `AntiClaude-0.2.3-macos-arm64.zip` | Application archive |
| `SHA256SUMS.txt` | SHA-256 checksums for both archives |

Requires macOS 14 or later on Apple silicon. The app uses an ad hoc signature and ships without notarization. It can also be built from source.

## Validation

Automated checks cover VPN detection, packet rules, socket binding, browser behavior, and native messaging.
