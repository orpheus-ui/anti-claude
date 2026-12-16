#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/clang-cache"
mkdir -p .build/cache .build/clang-cache
configuration="${BUILD_CONFIGURATION:-debug}"
version=$(<Configuration/Version.txt)
build_number=$(<Configuration/BuildNumber.txt)
sparkle_distribution=""
if [[ -n "${SPARKLE_PUBLIC_KEY:-}" ]]; then
    sparkle_distribution=$(zsh Scripts/prepare-sparkle.sh)
fi
for product in AntiClaude AntiClaudeFirewall; do
    sparkle_flags=()
    if [[ "$product" == AntiClaude && -n "$sparkle_distribution" ]]; then
        sparkle_flags=(-Xswiftc -F -Xswiftc "$sparkle_distribution"
                       -Xlinker -rpath -Xlinker '@executable_path/../Frameworks')
    fi
    swift build --disable-sandbox --cache-path .build/cache -c "$configuration" --product "$product" "${sparkle_flags[@]}" \
        -Xswiftc -debug-prefix-map -Xswiftc "$PWD=/src/anti-claude" \
        -Xswiftc -file-prefix-map -Xswiftc "$PWD=/src/anti-claude"
    # Global SwiftPM compiler flags can trigger a rebuild for the next product.
    bin_path=$(swift build --disable-sandbox --cache-path .build/cache -c "$configuration" --show-bin-path)
    app_path="$PWD/build/AntiClaude.app"
    mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources"
    cp "$bin_path/$product" "$app_path/Contents/MacOS/$product"
done
frameworks="$app_path/Contents/Frameworks"
sparkle_license="$app_path/Contents/Resources/Sparkle-LICENSE.txt"
rm -rf "$frameworks/Sparkle.framework"
rm -f "$sparkle_license"
if [[ -n "$sparkle_distribution" ]]; then
    mkdir -p "$frameworks"
    ditto --noextattr --noqtn "$sparkle_distribution/Sparkle.framework" "$frameworks/Sparkle.framework"
    cp "$sparkle_distribution/LICENSE" "$sparkle_license"
fi
if [[ ! -f Assets/AppIcon.icns ]]; then
    swiftc -parse-as-library -module-cache-path .build/clang-cache Scripts/GenerateArtwork.swift -o .build/generate-artwork
    .build/generate-artwork build/Artwork
    iconutil -c icns build/Artwork/AppIcon.iconset -o Assets/AppIcon.icns
fi
cp Assets/AppIcon.icns "$app_path/Contents/Resources/AppIcon.icns"
python3 - "$app_path" "$version" "$build_number" <<'PY'
import base64
import os
import plistlib
import re
import sys
from pathlib import Path
release_version, build_number = sys.argv[2:]
if not re.fullmatch(r"[1-9][0-9]*", build_number):
    sys.exit("Configuration/BuildNumber.txt must contain a positive integer.")
# Keep the existing bundle ID so upgrades retain user preferences.
info = {"CFBundleExecutable": "AntiClaude", "CFBundleIdentifier": "io.github.anticlaude.preview",
        "CFBundleName": "Anti-Claude", "CFBundleDisplayName": "Anti-Claude",
        "CFBundlePackageType": "APPL", "CFBundleVersion": build_number,
        "CFBundleShortVersionString": release_version, "CFBundleIconFile": "AppIcon", "GuardReleaseVersion": release_version,
        "LSUIElement": True, "LSMinimumSystemVersion": "14.0",
        "NSHumanReadableCopyright": "Copyright © 2026 Anti-Claude contributors. MIT License."}
if public_key := os.environ.get("SPARKLE_PUBLIC_KEY"):
    try:
        valid_key = len(base64.b64decode(public_key, validate=True)) == 32
    except ValueError:
        valid_key = False
    if not valid_key:
        sys.exit("SPARKLE_PUBLIC_KEY must be a base64-encoded Ed25519 public key.")
    info.update(
        SUFeedURL="https://github.com/orpheus-ui/anti-claude/releases/latest/download/appcast.xml",
        SUPublicEDKey=public_key,
        SUVerifyUpdateBeforeExtraction=True,
        SURequireSignedFeed=True,
        SUAllowsKeyRotationBeforeExtraction=False,
        SUAllowsPackageUpdates=False,
        SUEnableAutomaticChecks=False,
        SUAllowsAutomaticUpdates=False,
        SUScheduledCheckInterval=6 * 60 * 60,
    )
with (Path(sys.argv[1]) / "Contents/Info.plist").open("wb") as output:
    plistlib.dump(info, output)
PY
python3 Scripts/sanitize-binary.py "$app_path/Contents/MacOS/AntiClaude"
python3 Scripts/sanitize-binary.py "$app_path/Contents/MacOS/AntiClaudeFirewall"
codesign --force --sign - "$app_path/Contents/MacOS/AntiClaudeFirewall"
codesign --force --sign - "$app_path"
codesign --verify --deep --strict "$app_path"
python3 Scripts/privacy-audit.py "$app_path"
print "Anti-Claude ready: $app_path"
