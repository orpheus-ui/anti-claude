# Privacy

## Menu bar application

Anti-Claude reads macOS VPN service names, connection states, and interface associations locally. It keeps that service metadata in process memory and does not inspect conversations or collect analytics.

The Claude firewall changes a dedicated macOS Packet Filter ruleset after administrator approval. A local helper reads VPN interface and address changes from macOS and updates the rules. The helper exposes a local status containing the mode, phase, and system uptime. Turning off the firewall or restarting the Mac clears the rules and stops the helper. The helper makes no network requests. The optional startup service stores the opted-in macOS account’s numeric user ID locally and observes console sign-in changes. Disabling startup removes the service, its installed helper, and the saved account identifier.

## Desktop launch preference

The optional Desktop timezone selection is stored in local application preferences. On an explicit launch request, Anti-Claude supplies the selected `TZ` value to Claude through macOS Launch Services. It does not forward its own process environment, change the system timezone, read Claude's profile or conversations, or install a certificate. Anti-Claude does not send the preference to a project server. Claude may itself read and transmit its effective timezone, subject to its own data handling.

**Match with VPN** is off by default and requires an explicit disclosure/opt-in. When enabled, Cloudflare DNS and ipapi.is receive VPN-bound requests and normal connection metadata including the VPN's public exit IP. The app does not send VPN service names, local paths, conversations, or credentials. Lookups run on verified tunnel changes, explicit refresh, and Desktop launch, rather than periodic polling. Raw responses and IP/location history are not persisted or logged; only the validated timezone is retained in memory. Choosing a manual timezone or **Use Mac timezone** disables automatic matching. See [Desktop timezone](DESKTOP-TIMEZONE.md) for verification, service limits, and compatibility boundaries.

## Update checks

Optional automatic IP source checks use a verified VPN interface for Cloudflare DNS and the official Anthropic IP range document. These services receive the VPN exit IP and normal connection metadata. The app caches public IP ranges and the time of the last successful check locally. Toggle these checks in **Settings**.

Release builds check a signed update feed on GitHub. **Settings** offers a toggle for scheduled checks and a manual check. When you choose to install an update, the app downloads the signed ZIP from GitHub, verifies it, installs it, and relaunches. Source builds check the public releases API instead. GitHub receives normal connection metadata including the public IP address and a user agent containing the app version. Update requests carry no VPN service names, local paths, Desktop timezone preferences, credentials, or conversations.

## Experimental enforcement build

The experimental extension evaluates application attribution and network destination/interface metadata locally. Its current implementation retains guarded destination addresses in memory for the provider's lifetime. It does not intentionally log payloads, conversation text, or browsing history.

The application reads aggregate filter health through local XPC. The native messaging helper exposes readiness to the browser companion; it does not expose settings changes, network contents, or an internet-facing endpoint.

## Browser companion

The companion temporarily stores the destination of a blocked Claude navigation in browser session storage so the user can retry it. The value is removed when the tab closes and is not sent to the native helper or a project server. Loading the companion requires browser permissions for the listed Claude domains and native messaging.

## Development and publication

Build logs, signing files, user-specific IDE state, diagnostic output, and generated archives are excluded from the source export. Example addresses in fixtures are synthetic. Public repository pages and download infrastructure are hosted by GitHub and are subject to GitHub's own policies.
