#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
version=$(<Configuration/PreviewVersion.txt)
architecture=$(uname -m)
if [[ "$architecture" != arm64 ]]; then
    print -u2 "This release recipe currently supports Apple silicon only."
    exit 1
fi
BUILD_CONFIGURATION=release zsh Scripts/build-preview.sh
stage="$PWD/build/release-staging"
output="$PWD/dist"
mkdir -p "$stage" "$output"
ditto --norsrc --noextattr --noqtn build/AntiClaude-Preview.app "$stage/AntiClaude-Preview.app"
ln -sfn /Applications "$stage/Applications"
cp LICENSE "$stage/LICENSE.txt"
cp docs/RELEASE-NOTES.md "$stage/RELEASE-NOTES.md"
cp Assets/mark.svg "$stage/mark.svg"
python3 Scripts/write-release-guide.py "$stage"
python3 Scripts/privacy-audit.py "$stage"
archive="AntiClaude-$version-macos-$architecture"
ditto --norsrc --noextattr --noqtn -c -k --keepParent build/AntiClaude-Preview.app "$output/$archive.zip"
hdiutil create -volname "Anti-Claude Preview" -srcfolder "$stage" -format UDZO -ov "$output/$archive.dmg"
python3 - "$output" "$archive" <<'PY'
import hashlib
import sys
from pathlib import Path
directory = Path(sys.argv[1])
lines = []
for suffix in ["dmg", "zip"]:
    name = sys.argv[2] + "." + suffix
    digest = hashlib.sha256((directory / name).read_bytes()).hexdigest()
    lines.append(f"{digest}  {name}\n")
(directory / "SHA256SUMS.txt").write_text("".join(lines))
print("Release archives and SHA-256 checksums generated.")
PY
