#!/usr/bin/env python3
import json
import shutil
from pathlib import Path

root = Path(__file__).resolve().parent.parent
destination = root / "build/BrowserExtension-Firefox"
shutil.copytree(root / "BrowserExtension", destination, dirs_exist_ok=True)
manifest_path = destination / "manifest.json"
manifest = json.loads(manifest_path.read_text())
manifest["background"] = {"scripts": ["background.js"]}
manifest["browser_specific_settings"] = {"gecko": {"id": "anti-claude@local", "strict_min_version": "128.0",
    "data_collection_permissions": {"required": ["none"]}}}
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
print(destination)
