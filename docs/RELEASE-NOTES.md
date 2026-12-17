# Anti-Claude 0.2.2

This release restores tunnel verification for ExpressVPN 13.0.8. Anti-Claude reads the connected VPN service’s extended status if the standard service records are missing, then checks that the reported address matches the live tunnel.

## Update from 0.2.1

1. Open the shield menu and choose **Settings → Check for Updates…**.
2. Install the update and let Anti-Claude relaunch.
3. If ExpressVPN is connected and the firewall still shows **Blocked**, click **Retry** and approve the administrator prompt to refresh the running firewall helper.
4. If **Start firewall at login** is enabled, toggle it off and back on to refresh the helper used at sign-in.

New users can copy the app from the disk image to Applications, then use **Enable firewall** from the shield menu.

## Downloads

| Asset | Purpose |
| --- | --- |
| `AntiClaude-0.2.2-macos-arm64.dmg` | Disk image with the app and quick-start guide |
| `AntiClaude-0.2.2-macos-arm64.zip` | Application archive |
| `SHA256SUMS.txt` | SHA-256 checksums for both archives |

Requires macOS 14 or later on Apple silicon. The app uses an ad hoc signature and ships without notarization. It can also be built from source.

## Validation

The updated detector verified a live ExpressVPN 13.0.8 tunnel. Automated checks cover VPN detection, packet rules, socket binding, browser behavior, and native messaging.
