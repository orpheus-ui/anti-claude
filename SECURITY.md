# Security

The packaged app uses macOS Packet Filter to limit Anthropic’s published addresses to verified VPN tunnels. This covers a defined endpoint list. Auxiliary services, proxies, and alternate providers can use other addresses.

## Support status

| Component | Status |
| --- | --- |
| Claude firewall | macOS Packet Filter for Anthropic’s published addresses |
| Network extension implementation | Experimental source; signing and integration validation required |
| Browser companion | Development companion; requires an installed enforcement build |

## Reporting a vulnerability

Use [GitHub private vulnerability reporting](https://github.com/orpheus-ui/anti-claude/security/advisories/new) when available. If private reporting is unavailable, open a public issue requesting a private reporting channel without publishing exploit details or sensitive data.

Include affected versions, expected and observed behavior, and a minimal reproduction using synthetic data. Never send real API keys, VPN credentials, certificates, private endpoints, browsing history, or personal system logs.

## Enforcement model and limits

The experimental filter accepts interfaces associated with connected macOS VPN services and checks the interface used by guarded packets. Metadata must remain fresh. VPN availability is not proof of remote provider identity or a guarantee that all application traffic uses the VPN.

The filter targets Claude process identities, known domains, and bundled core IP ranges. Shared destination addresses may affect unrelated applications. Indirect proxies, hidden hostnames, reused connections, boot-time ordering, extension crashes, and the first packet of a new flow require additional validation or coverage.

Do not claim that a change is leak-proof based only on unit tests. Signed builds require system-level validation with TCP, UDP/QUIC, IPv4, IPv6, sleep/wake, network changes, split tunneling, and failure scenarios.

## Publication checks

The release process exports an explicit source allowlist, strips debug metadata and local runtime paths from executables, and scans source and unpacked bundles for common credential patterns and local account/path markers. These checks reduce accidental disclosure; they do not prove the absence of every possible secret or security vulnerability.
