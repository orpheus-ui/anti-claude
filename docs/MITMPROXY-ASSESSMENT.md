# mitmproxy backend assessment

Status: **not accepted as a standalone enforcement backend**. Reviewed and tested on 2026-12-12.

## Scope

The experiment used mitmproxy 12.3.1 from the official Homebrew cask. The packaged redirector reports version 2.0; its bundle signature passed strict recursive verification. The redirector was inspected but was not installed or activated. Tests used a localhost-only regular proxy and a dedicated libcurl executable requesting `https://example.com/`. No Claude session, account, or conversation was used.

No trusted certificate, system DNS change, packet-filter rule, or additional macOS network extension was installed by this experiment. mitmproxy's automatically generated development certificate files remained in an ignored local test directory and were never trusted.

## Encrypted connection test

`ignore_hosts=.*` disabled TLS interception. `show_ignored_hosts=true` exposed encrypted TCP flow events to the test addon. The client retained normal server certificate verification. The addon kept only the current encrypted chunk, not a traffic history.

| Step | Result |
| --- | --- |
| Gate open; first HTTPS request | HTTP 200; one new connection |
| Gate open; second request on the same handle | HTTP 200; zero new connections, confirming reuse |
| Gate closed | The addon closed active transport writers; a subsequent request failed without an HTTP response |
| Gate reopened | A new HTTPS connection succeeded with HTTP 200 |

The standard `Flow.kill()` API did not close the idle TCP transport in the first experiment. The successful version accessed internal proxy-server connection/transport objects. This is not a stable integration contract. Upstream also documents an in-transit limitation in the [12.3.1 flow implementation](https://github.com/mitmproxy/mitmproxy/blob/v12.3.1/mitmproxy/flow.py).

This test demonstrates control of an owned encrypted connection. It does **not** demonstrate complete Claude filtering, VPN egress binding, or safe behavior after a controller crash.

## Why the redirector is insufficient by itself

The reviewed [redirector implementation](https://github.com/mitmproxy/mitmproxy_rs/blob/v0.12.15/mitmproxy-macos/redirector/network-extension/TransparentProxyProvider.swift) cancels the proxy when its control channel fails. It also declines flows when process attribution or interception configuration is unavailable, or when an IPC handshake cannot be created. Declining a transparent-proxy flow leaves it to the system rather than enforcing a deny verdict.

Its [documented local-capture scope](https://docs.mitmproxy.org/stable/concepts/modes/) is outgoing traffic. There is no demonstrated persistent policy requiring Claude traffic to use a verified VPN interface after the proxy stops.

A watchdog restarting the proxy would leave a potential bypass interval. Automatically installing package updates at launch would also interrupt the component responsible for interception. Neither is sufficient for a security claim.

## Decision

Do not replace the app's inactive enforcement status with a protected status based on this experiment. A usable design would need an independently enforced default-deny policy, verified VPN egress, startup/crash protection, and live IPv4/IPv6, TCP/UDP/QUIC, sleep/wake, reconnect, and existing-connection tests.

For comparison, an earlier FreeSnitch 1.5.0 process-rule test blocked a fresh probe connection but allowed an existing connection to carry another request after a rule change. That was a rule-revocation test, not evidence of an observed Claude leak or an actual VPN-disconnect test.
