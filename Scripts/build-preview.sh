#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/clang-cache"
mkdir -p .build/cache .build/clang-cache
configuration="${BUILD_CONFIGURATION:-debug}"
version=$(<Configuration/PreviewVersion.txt)
swift build --disable-sandbox --cache-path .build/cache -c "$configuration" --product AntiClaude \
    -Xswiftc -debug-prefix-map -Xswiftc "$PWD=/src/anti-claude" \
    -Xswiftc -file-prefix-map -Xswiftc "$PWD=/src/anti-claude"
bin_path=$(swift build --disable-sandbox --cache-path .build/cache -c "$configuration" --show-bin-path)
preview_path="$PWD/build/AntiClaude-Preview.app"
mkdir -p "$preview_path/Contents/MacOS" "$preview_path/Contents/Resources"
cp "$bin_path/AntiClaude" "$preview_path/Contents/MacOS/AntiClaude"
if [[ ! -f Assets/AppIcon.icns ]]; then
    swiftc -parse-as-library -module-cache-path .build/clang-cache Scripts/GenerateArtwork.swift -o .build/generate-artwork
    .build/generate-artwork build/Artwork
    iconutil -c icns build/Artwork/AppIcon.iconset -o Assets/AppIcon.icns
fi
cp Assets/AppIcon.icns "$preview_path/Contents/Resources/AppIcon.icns"
python3 - "$preview_path" "$version" <<'PY'
import plistlib
import sys
from pathlib import Path
release_version = sys.argv[2]
short_version, preview_number = release_version.split("-preview.", 1)
build_number = str(int(preview_number) + 1)
info = {"CFBundleExecutable": "AntiClaude", "CFBundleIdentifier": "io.github.anticlaude.preview",
        "CFBundleName": "Anti-Claude Preview", "CFBundleDisplayName": "Anti-Claude Preview",
        "CFBundlePackageType": "APPL", "CFBundleVersion": build_number,
        "CFBundleShortVersionString": short_version, "CFBundleIconFile": "AppIcon", "GuardReleaseVersion": release_version,
        "LSUIElement": True, "LSMinimumSystemVersion": "14.0",
        "NSHumanReadableCopyright": "Copyright © 2026 Anti-Claude contributors. MIT License."}
with (Path(sys.argv[1]) / "Contents/Info.plist").open("wb") as output:
    plistlib.dump(info, output)
PY
python3 Scripts/sanitize-binary.py "$preview_path/Contents/MacOS/AntiClaude"
codesign --force --sign - "$preview_path"
codesign --verify --strict "$preview_path"
python3 Scripts/privacy-audit.py "$preview_path"
print "Preview ready: $preview_path"
