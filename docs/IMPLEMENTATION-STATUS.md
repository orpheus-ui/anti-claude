# Implementation status

Anti-Claude is intended to block Claude Desktop and Claude websites whenever their traffic cannot use a verified VPN, while keeping other apps and websites online. The Swift menu bar preview detects VPNs and displays their names. It does not enforce blocking.

## What is implemented

- The menu bar shows VPN status and puts connection details in a native menu. VPN detection uses macOS service and interface information and does not depend on a particular VPN brand. A browser proxy does not qualify as a VPN.
- The Desktop timezone selector supports manual IANA timezones and an opt-in **Match with VPN** setting. Matching uses a request bound to the VPN interface to estimate the exit timezone. Applying the timezone requires a fresh Claude Desktop launch through Anti-Claude. The preview disables that launch action until active traffic protection is available.
- The app can check GitHub releases for updates. It also checks [Anthropic's published IP ranges](https://platform.claude.com/docs/en/api/ip-addresses#inbound-ip-addresses) at most once per day after a successful check, through a verified VPN. If the source cannot be reached or parsed, the app retains the previous data. Source changes do not modify a firewall.
- The experimental Network Extension targets recognized Claude processes, identifiable Claude domains, and the bundled IPv4 and IPv6 ranges. It no longer treats every browser connection or unattributed flow as Claude traffic. The browser companion has a local warning page and depends on the native filter for live protection status.
- A separate Packet Filter (PF) experiment generates rules for the published core destinations. The rules passed macOS syntax checks without loading them. The preview installs no PF rules.

## Validation and remaining work

The local checks passed 48 Swift tests, browser companion tests, six native messaging checks, and IPv4/IPv6 socket binding checks. The Swift tests exercised Claude-only scope and PF rule syntax. They did not exercise an active firewall.

Before distributing an enforcement build, verify that existing Claude connections cannot fall back to Wi-Fi or Ethernet during VPN loss, and that unrelated websites and apps stay online. Include split tunneling, IPv4 and IPv6, TCP and QUIC, sleep and reconnect, and failure or restart of the filter. Published IP ranges do not cover all auxiliary endpoints and proxies. The experimental Network Extension needs Apple signing and approval. The evaluated third-party options have not demonstrated reliable enforcement for this scope. See the [development guide](DEVELOPMENT.md) and [mitmproxy assessment](MITMPROXY-ASSESSMENT.md).
