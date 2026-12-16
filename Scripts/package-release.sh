#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
version=$(<Configuration/Version.txt)
architecture=$(uname -m)
if [[ "$architecture" != arm64 ]]; then
    print -u2 "This release recipe currently supports Apple silicon only."
    exit 1
fi
export SPARKLE_PUBLIC_KEY=$(<Configuration/SparklePublicKey.txt)
sparkle_distribution=$(zsh Scripts/prepare-sparkle.sh)
signing_options=(--account anti-claude-releases)
if [[ -n "${SPARKLE_SIGNING_KEY_FILE:-}" ]]; then
    signing_options=(--ed-key-file "$SPARKLE_SIGNING_KEY_FILE")
    mkdir -p .build/clang-cache
    signing_public_key=$(swift -module-cache-path "$PWD/.build/clang-cache" -e '
        import CryptoKit
        import Foundation

        guard let text = try? String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8),
              let seed = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) else {
            fputs("Expected an exported 32-byte Sparkle signing key.\n", stderr)
            exit(1)
        }
        print(key.publicKey.rawRepresentation.base64EncodedString())
    ' "$SPARKLE_SIGNING_KEY_FILE")
else
    signing_public_key=$("$sparkle_distribution/bin/generate_keys" --account anti-claude-releases -p)
fi
if [[ "$SPARKLE_PUBLIC_KEY" != "$signing_public_key" ]]; then
    print -u2 "SPARKLE_PUBLIC_KEY does not match the selected Anti-Claude release signing key."
    exit 1
fi
BUILD_CONFIGURATION=release zsh Scripts/build-app.sh
output="${RELEASE_OUTPUT_DIR:-$PWD/dist}"
mkdir -p "$PWD/build/release-staging" "$output"
work_dir=$(mktemp -d "$PWD/build/release-staging/$version.XXXXXX")
trap 'rm -rf "$work_dir"' EXIT
stage="$work_dir/image"
assets="$work_dir/assets"
mkdir -p "$stage" "$assets"
ditto --norsrc --noextattr --noqtn build/AntiClaude.app "$stage/AntiClaude.app"
ln -sfn /Applications "$stage/Applications"
cp LICENSE "$stage/LICENSE.txt"
cp docs/RELEASE-NOTES.md "$stage/RELEASE-NOTES.md"
cp Assets/mark.svg "$stage/mark.svg"
python3 Scripts/write-release-guide.py "$stage"
python3 Scripts/privacy-audit.py "$stage"
archive="AntiClaude-$version-macos-$architecture"
ditto --norsrc --noextattr --noqtn -c -k --keepParent build/AntiClaude.app "$assets/$archive.zip"
cp docs/RELEASE-NOTES.md "$assets/$archive.md"
"$sparkle_distribution/bin/generate_appcast" "${signing_options[@]}" \
    --download-url-prefix "https://github.com/orpheus-ui/anti-claude/releases/download/v$version/" \
    --embed-release-notes --maximum-deltas 0 "$assets"
hdiutil create -volname "Anti-Claude" -srcfolder "$stage" -format UDZO "$assets/$archive.dmg"
python3 - "$assets" "$archive" <<'PY'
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
mv -f "$assets/$archive.zip" "$assets/$archive.dmg" "$assets/SHA256SUMS.txt" "$assets/appcast.xml" "$output/"
