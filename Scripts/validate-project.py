#!/usr/bin/env python3
import json
import plistlib
import subprocess
from pathlib import Path
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parent.parent
for path in (root / "Configuration").iterdir():
    if path.suffix in [".plist", ".entitlements"]:
        with path.open("rb") as stream:
            plistlib.load(stream)
for path in (root / "AntiClaude.xcodeproj/xcshareddata/xcschemes").glob("*.xcscheme"):
    ET.parse(path)
subprocess.run(["plutil", "-lint", str(root / "AntiClaude.xcodeproj/project.pbxproj")], check=True)
manifest = json.loads((root / "BrowserExtension/manifest.json").read_text())
for resource in manifest["declarative_net_request"]["rule_resources"]:
    rules = json.loads((root / "BrowserExtension" / resource["path"]).read_text())
    assert rules and rules[0]["action"]["type"] == "redirect"
for path in (root / "BrowserExtension").glob("*.js"):
    subprocess.run(["node", "--check", str(path)], check=True)
print("Project, property lists, schemes, extension manifest and JavaScript validated.")
