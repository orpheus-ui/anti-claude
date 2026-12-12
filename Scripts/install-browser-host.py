#!/usr/bin/env python3
"""Register the signed app's read-only native messaging helper for this user."""
import argparse
import json
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--app", type=Path, default=Path("/Applications/AntiClaude.app"))
parser.add_argument("--browser", choices=["chrome", "brave", "edge", "chromium", "firefox"], required=True)
parser.add_argument("--extension-id", help="Chromium extension ID from its Extensions page")
args = parser.parse_args()
helper = args.app.resolve() / "Contents/MacOS/GuardBridge"
if not helper.is_file():
    parser.error(f"Native helper not found: {helper}. Build and install the signed Xcode app first.")
locations = {
    "chrome": "Google/Chrome/NativeMessagingHosts", "brave": "BraveSoftware/Brave-Browser/NativeMessagingHosts",
    "edge": "Microsoft Edge/NativeMessagingHosts", "chromium": "Chromium/NativeMessagingHosts",
    "firefox": "Mozilla/NativeMessagingHosts",
}
manifest = {"name": "io.github.anticlaude", "description": "Anti-Claude filter status (read only)",
            "path": str(helper), "type": "stdio"}
if args.browser == "firefox":
    manifest["allowed_extensions"] = ["anti-claude@local"]
else:
    import re
    if not args.extension_id or not re.fullmatch("[a-p]{32}", args.extension_id):
        parser.error("Supply the 32-letter --extension-id shown by your browser.")
    manifest["allowed_origins"] = [f"chrome-extension://{args.extension_id}/"]
directory = Path.home() / "Library/Application Support" / locations[args.browser]
directory.mkdir(parents=True, exist_ok=True)
destination = directory / "io.github.anticlaude.json"
destination.write_text(json.dumps(manifest, indent=2) + "\n")
print(f"Registered {destination}")
