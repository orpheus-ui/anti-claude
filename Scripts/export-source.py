#!/usr/bin/env python3
"""Create an allowlisted public source tree, excluding local configuration and builds."""
import shutil
from pathlib import Path

root = Path(__file__).resolve().parent.parent
destination = root / "build/public-source"
if destination.exists(): shutil.rmtree(destination)
destination.mkdir(parents=True)
files = [".gitignore", "Package.swift", "README.md", "LICENSE", "CHANGELOG.md", "CONTRIBUTING.md", "SECURITY.md"]
directories = ["Sources", "Tests", "Scripts", "Configuration", "AntiClaude.xcodeproj", "Assets", "docs", ".github", "BrowserExtension"]
ignore = shutil.ignore_patterns("Local.xcconfig", "*.xcuserstate", "xcuserdata", ".DS_Store", "__pycache__", "*.pyc", "*.log", ".env", "*.p12", "*.pem", "*.key", "*.mobileprovision", "*.provisionprofile")
for name in files:
    shutil.copy2(root / name, destination / name)
for name in directories:
    shutil.copytree(root / name, destination / name, ignore=ignore)
print("Public source exported using the explicit project-file allowlist.")
