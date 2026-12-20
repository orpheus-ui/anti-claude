# Anti-Claude 0.2.4

**Build 10** shows the installed version beside Anti-Claude in the shield menu. Open **Settings** to see the build number above the update controls. If you installed build 9, check for updates to get this change.

You can now launch Claude Desktop with a custom timezone from the standard macOS app.

1. Connect your VPN and enable the firewall.
2. Choose **Desktop timezone** and select a city or **Match with VPN**. Matching shares the VPN exit IP with Cloudflare DNS and ipapi.is.
3. Fully quit Claude Desktop, then choose **Open Claude Desktop** from the shield menu.

The setting applies to a fresh launch through Anti-Claude and leaves the Mac timezone unchanged. If matching fails, launch pauses until you retry or choose a manual timezone.

Firewall shutoff and VPN timezone consent now open inside the menu-bar panel. You can confirm or cancel without a separate alert taking focus.

## Update

1. Open the shield menu and choose **Settings → Check for Updates…**.
2. Install the update and let Anti-Claude relaunch.

To stop an active firewall, select **Turn off…**, then **Turn off** and approve the macOS administrator prompt. **Keep on** returns to the overview.

New users can copy the app from the disk image to Applications, then use **Enable firewall** from the shield menu.

## Downloads

| Asset | Purpose |
| --- | --- |
| `AntiClaude-0.2.4-macos-arm64.dmg` | Disk image with the app and quick-start guide |
| `AntiClaude-0.2.4-macos-arm64.zip` | Application archive |
| `SHA256SUMS.txt` | SHA-256 checksums for both archives |

Requires macOS 14 or later on Apple silicon. The app uses an ad hoc signature and ships without notarization. It can also be built from source.

## Validation

Automated checks cover VPN detection, packet rules, socket binding, browser behavior, and native messaging.

[Source for build 10](https://github.com/orpheus-ui/anti-claude/tree/v0.2.4-build.10)
