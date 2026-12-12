#!/usr/bin/env python3
"""Scan publishable source or an unpacked bundle without printing matched secrets."""
import argparse
import re
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("path", type=Path)
args = parser.parse_args()
root = args.path.resolve()
excluded = {".git", ".build", "build", "dist", ".swiftpm", "__pycache__", "xcuserdata"}
patterns = {
    "private key": re.compile(rb"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----"),
    "GitHub token": re.compile(rb"(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})"),
    "API credential": re.compile(rb"(?:sk-ant-[A-Za-z0-9_-]{20,}|sk-proj-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|AIza[0-9A-Za-z_-]{30,})"),
    "credential assignment": re.compile(rb"(?im)^\s*(?:password|api_key|access_token|secret_key)\s*[:=]\s*['\"]?[A-Za-z0-9_+/=-]{16,}"),
}
private_markers = {
    "local user directory": b"/" + b"Users/",
    "temporary user directory": b"/" + b"var/folders/",
    "private temporary directory": b"/private/" + b"var/folders/",
    "local checkout path": str(Path(__file__).resolve().parent.parent).encode(),
}
if len(Path.home().name) >= 5:
    private_markers["local account name"] = Path.home().name.encode()
forbidden_names = {"Local.xcconfig", ".env", "id_rsa", "id_ed25519", ".DS_Store"}
forbidden_extensions = {".p12", ".pfx", ".pem", ".key", ".mobileprovision", ".provisionprofile"}
failures = []
count = 0
for path in sorted(root.rglob("*")):
    relative = path.relative_to(root)
    if not path.is_file() or any(part in excluded for part in relative.parts):
        continue
    count += 1
    if path.name in forbidden_names or path.suffix in forbidden_extensions:
        failures.append((str(relative), "private configuration or credential file"))
    content = path.read_bytes()
    for label, pattern in patterns.items():
        if pattern.search(content): failures.append((str(relative), label))
    for label, marker in private_markers.items():
        if marker and marker in content: failures.append((str(relative), label))
if failures:
    for filename, label in failures: print(f"FAIL {filename}: {label}")
    raise SystemExit(1)
print(f"Privacy audit passed: {count} files; no matching credentials or local identity/path markers.")
print("Pattern checks are not a guarantee that all possible sensitive information is absent.")
