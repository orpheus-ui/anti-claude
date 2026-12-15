# Implementation status

Anti-Claude is intended to block Claude Desktop, Claude websites, and the native Claude Code CLI whenever their traffic cannot use a verified VPN, while keeping other apps and websites online. The preview can run a temporary macOS Packet Filter test for Anthropic’s published ranges.

## What is implemented

- The menu bar shows VPN status and connection details inside a fixed-size panel. VPN detection uses macOS service and interface information, including native IPsec interfaces, and has no provider list. A connection reported by macOS with no verifiable tunnel is shown by name with a separate status. A browser proxy does not qualify as a VPN.
- The Desktop timezone selector supports manual IANA timezones and an opt-in **Match with VPN** setting. Matching uses a request bound to the VPN interface to estimate the exit timezone. Applying the timezone requires a fresh Claude Desktop launch through Anti-Claude. The preview disables that launch action until active traffic protection is available.
- The app can check GitHub releases for updates. It also checks [Anthropic's published IP ranges](https://platform.claude.com/docs/en/api/ip-addresses#inbound-ip-addresses) at most once per day after a successful check, through a verified VPN. If the source cannot be reached or parsed, the app retains the previous data. Source changes do not modify a firewall.
- The experimental Network Extension targets recognized Claude processes, identifiable Claude domains, and the bundled IPv4 and IPv6 ranges. It no longer treats every browser connection or unattributed flow as Claude traffic. The browser companion has a local warning page and depends on the native filter for live protection status.
- The filter checks the signing identifiers of both the responsible app and the process opening the connection. This covers the native CLI identifier `com.anthropic.claude-code` when macOS reports it alongside Terminal. Traffic from separate CLI tools or child processes still depends on the identity or destination macOS exposes.
- The preview can load temporary Packet Filter rules for the published core destinations after administrator approval. VPN exceptions are explicitly refreshed from the current macOS service. The preview can remove its own rules.

## Validation and remaining work

The local checks passed 52 Swift tests, seven browser companion tests, six native messaging checks, and IPv4/IPv6 socket binding checks. A separate live PF test dropped an unauthenticated IPv4 request to the Claude API and incremented the block counter while an unrelated HTTPS request returned 200. The live VPN diagnostic verified ExpressVPN and listed disconnected Streisand and V2BOX profiles.

Before distributing an enforcement build, verify that existing Claude connections cannot fall back to Wi-Fi or Ethernet during VPN loss, and that unrelated websites and apps stay online. Include split tunneling, IPv4 and IPv6, TCP and QUIC, sleep and reconnect, and failure or restart of the filter. Published IP ranges do not cover all auxiliary endpoints and proxies. The experimental Network Extension needs Apple signing and approval. The evaluated third-party options have not demonstrated reliable enforcement for this scope. See the [development guide](DEVELOPMENT.md) and [mitmproxy assessment](MITMPROXY-ASSESSMENT.md).
