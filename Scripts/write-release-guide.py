#!/usr/bin/env python3
import sys
from pathlib import Path

destination = Path(sys.argv[1])
root = Path(__file__).resolve().parent.parent
release_version = root.joinpath("Configuration/PreviewVersion.txt").read_text().strip()
destination.joinpath("Start Here.html").write_text('''<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Anti-Claude · Developer Preview</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#f5f2eb;color:#292d26;font:15px/1.65 -apple-system,BlinkMacSystemFont,sans-serif}
main{max-width:740px;margin:64px auto;padding:0 32px}header{display:flex;align-items:center;gap:14px;font-weight:600}
img{width:54px;height:54px}.badge{margin-left:auto;font:10px monospace;letter-spacing:1.4px;color:#8b633f}
h1{font:400 48px/1.1 Georgia,serif;letter-spacing:-1.5px;margin:48px 0 22px}p{color:#6e7267;max-width:590px}
.notice{padding:20px 24px;background:#eae5da;border:1px solid #dad3c5;border-radius:12px;margin:28px 0}
.notice strong{display:block;font-size:17px}.notice p{margin:6px 0 0}ol{padding-left:20px}li{padding:5px 0}
footer{border-top:1px solid #d8d5cc;margin-top:40px;padding-top:18px;font-size:11px;color:#7a7d72}a{color:#8b5638}
</style><main><header><img src="mark.svg" alt="Anti-Claude"><span>anti-claude</span><span class="badge">DEVELOPER PREVIEW</span></header>
<h1>A small guard.<br>A clear connection.</h1>
<p>A native macOS menu bar utility for VPN-aware Claude access. This preview shows automatic VPN detection and the interface under development.</p>
<section class="notice"><strong>Local blocking test</strong><p>Choose Block now or Use current VPN to test Anthropic’s published IP ranges with macOS Packet Filter. macOS asks for administrator approval. Select Stop test to remove the temporary rules.</p></section>
<ol><li>Copy <strong>AntiClaude-Preview.app</strong> to <strong>Applications</strong>.</li><li>Open the app and click its shield icon in the menu bar.</li><li>Connect a macOS VPN to see its name and status automatically.</li></ol>
<p>Apple silicon · macOS 14+ · Version @RELEASE_VERSION@</p>
<p>The app is ad hoc signed and is not notarized. macOS may prevent it from opening. Developers can build from source; a signed enforcement release is not yet available.</p>
<p><a href="https://github.com/orpheus-ui/anti-claude">Source & documentation</a> · <a href="https://github.com/orpheus-ui/anti-claude/releases">Releases</a></p>
<footer>MIT License · Independent community project · No affiliation with Anthropic or VPN providers.</footer></main></html>'''.replace('@RELEASE_VERSION@', release_version))
