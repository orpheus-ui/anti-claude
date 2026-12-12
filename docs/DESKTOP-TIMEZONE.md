# Claude Desktop launch timezone

The optional **Desktop timezone** setting requests a timezone for a fresh Claude Desktop launch. It does not modify the Mac's system timezone, edit Claude's signed application, or decrypt network traffic.

## Use

1. Choose **Match with VPN**, **Use Mac timezone**, or a manual timezone from the menu bar panel. Canada presets include Toronto, Vancouver, Edmonton, Winnipeg, Regina, Halifax, and St. John's. Other IANA timezones are available in the regional menus.
2. Fully quit Claude Desktop. An already-running process cannot receive a new launch environment.
3. Connect a VPN with active traffic protection, then choose **Open Claude** in Anti-Claude. The preview does not offer protected launch.

**Use Mac timezone** removes Anti-Claude's custom launch request on the next launch. Regional identifiers include daylight-saving rules; a country name or fixed UTC offset is not a substitute for a timezone.

The selected identifier is stored in Anti-Claude's local preferences. The launcher uses Launch Services with only a `TZ` override and does not forward the controller's process environment. It refuses to relaunch an already-running app and never force-quits Claude. The launch action requires a currently verified VPN service and a ready filter.

## Match with VPN

Matching is provider-independent: it estimates the timezone of the VPN's public exit IP rather than parsing a provider name, location label, or branded application. It does not require an ExpressVPN integration or a provider account/API key.

Matching is off by default. Selecting it presents a disclosure before enabling lookups. After enabling, checks run when a verified VPN tunnel changes, on an explicit refresh, and before opening Claude. There is no periodic geolocation polling. Selecting a manual timezone or **Use Mac timezone** stops automatic matching.

Cloudflare's DNS-over-HTTPS endpoint resolves the fixed geolocation hostname, and [ipapi.is](https://ipapi.is/free-tier.html) returns an IANA timezone for the connection's public IP. Both HTTPS connections use mandatory Darwin `IP_BOUND_IF` / `IPV6_BOUND_IF` socket binding, with the selected interface index read back for verification. DNS is bootstrapped using a literal Cloudflare address; the geolocation connection uses the resolved literal address while retaining certificate verification for its hostname. System/browser proxies and redirects are not used. Replies are limited to 32 KiB.

Both services receive the VPN exit IP and normal connection metadata. The response is parsed in memory; the app retains only the validated timezone, not the public IP, coordinates, or city/country record. No raw response or lookup history is persisted or logged. In-flight requests have bounded timeouts; cancelled matching does not initiate the next lookup stage.

A fresh verified tunnel is required before and after lookup. The app invalidates a match when the verified tunnel changes. A disconnected, unverifiable, or ambiguous multi-tunnel configuration, invalid response, network error, or service limit prevents automatic launch. There is no silent fallback to the Mac timezone or an unbound connection; a manual selection remains available.

This architecture is designed for different providers, but universal compatibility has not been established. A provider must expose enough macOS service/interface metadata to verify its tunnel. Browser proxies and unidentified virtual adapters do not qualify. Live compatibility must be tested per provider. IPv4 and IPv6 transport binding have local socket tests. One live lookup through the currently verified VPN succeeded, with no returned IP or location logged; broader provider/network validation remains outstanding.

IP geolocation is approximate, especially for virtual VPN locations or differently routed destinations. Split tunneling can send Claude through a different path from the lookup; matching is not evidence that Claude traffic uses that VPN. Canada spans multiple timezones, so a country-only response is rejected. The anonymous service currently allows 30 lookups per exit IP per UTC day, shared with other users of that address; there are no automatic retries around that limit. Manual timezone selection is the fallback when lookup is unavailable.

## Verification and limits

On 2026-12-12, an isolated Electron 45.6.1 runtime matching the locally installed Claude runtime was tested with local content only. Both Toronto and Vancouver produced the expected timezone identifiers and winter/summer offsets in the main process, renderer, and worker. A native Foundation/Core Foundation probe also respected the per-process `TZ` variable. The app's actual Launch Services launcher was separately checked against the owned Electron test application.

These are runtime and launch-mechanism checks. Claude's actual requests, telemetry, native helpers, and server interpretation were not inspected or verified. Claude or a helper could choose a different source or override the environment.

Opening Claude independently of Anti-Claude does not apply this setting. It does not change the VPN exit IP, geographical location, account information, historical data, or region restrictions. The experiment did not successfully override locale: changing timezone must not be presented as changing language, region, or every location signal.

The feature is an experimental launch preference, not an anonymity or access guarantee. Network enforcement remains a separate, unfinished feature; see the [backend assessment](MITMPROXY-ASSESSMENT.md).
