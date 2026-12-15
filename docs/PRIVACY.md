# Privacy

## Preview application

The preview reads macOS VPN service names, connection states, and interface associations locally. It keeps that service metadata in process memory and does not inspect conversations or collect analytics.

The optional local blocking test changes a dedicated macOS Packet Filter ruleset after administrator approval. The rules match public destination ranges and the current VPN interface and addresses. macOS retains the rules and a local enable reference until the test is stopped or the Mac reboots. The test sends no data to a project server.

## Desktop launch preference

The optional Desktop timezone selection is stored in local application preferences. On an explicit launch request, Anti-Claude supplies the selected `TZ` value to Claude through macOS Launch Services. It does not forward its own process environment, change the system timezone, read Claude's profile or conversations, or install a certificate. Anti-Claude does not send the preference to a project server. Claude may itself read and transmit its effective timezone, subject to its own data handling.

**Match with VPN** is off by default and requires an explicit disclosure/opt-in. When enabled, Cloudflare DNS and ipapi.is receive VPN-bound requests and normal connection metadata including the VPN's public exit IP. The app does not send VPN service names, local paths, conversations, or credentials. Lookups run on verified tunnel changes, explicit refresh, and Desktop launch, rather than periodic polling. Raw responses and IP/location history are not persisted or logged; only the validated timezone is retained in memory. Choosing a manual timezone or **Use Mac timezone** disables automatic matching. See [Desktop timezone](DESKTOP-TIMEZONE.md) for verification, service limits, and compatibility boundaries.

## Update checks

Optional automatic IP source checks use a verified VPN interface for Cloudflare DNS and the official Anthropic IP range document. These services receive the VPN exit IP and normal connection metadata. The app caches public IP ranges and the time of the last successful check locally. Toggle these checks in **Settings**.

Automatic update checks contact GitHub's public releases API at launch and every six hours. **Settings** offers a toggle and a manual check. GitHub receives normal connection metadata, including the request's public IP and a user agent containing the application release version. The request contains no VPN service names, local paths, Desktop timezone preference, credentials, or conversations. No update is downloaded or installed automatically.

## Experimental enforcement build

The experimental extension evaluates application attribution and network destination/interface metadata locally. Its current implementation retains guarded destination addresses in memory for the provider's lifetime. It does not intentionally log payloads, conversation text, or browsing history.

The application reads aggregate filter health through local XPC. The native messaging helper exposes readiness to the browser companion; it does not expose settings changes, network contents, or an internet-facing endpoint.

## Browser companion

The companion temporarily stores the destination of a blocked Claude navigation in browser session storage so the user can retry it. The value is removed when the tab closes and is not sent to the native helper or a project server. Loading the companion requires browser permissions for the listed Claude domains and native messaging.

## Development and publication

Build logs, signing files, user-specific IDE state, diagnostic output, and generated archives are excluded from the source export. Example addresses in fixtures are synthetic. Public repository pages and download infrastructure are hosted by GitHub and are subject to GitHub's own policies.
