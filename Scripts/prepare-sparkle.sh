#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
version=2.10.1
checksum=1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
archive="$PWD/.build/Sparkle-$version.tar.xz"
distribution="$PWD/.build/sparkle-$version"
mkdir -p .build
if [[ ! -f "$archive" ]]; then
    download=$(mktemp "$archive.XXXXXX")
    trap 'rm -f "$download"' EXIT
    curl --fail --silent --show-error --location --retry 2 \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" \
        --output "$download"
    printf '%s  %s\n' "$checksum" "$download" | shasum -a 256 --check --status
    mv "$download" "$archive"
fi
printf '%s  %s\n' "$checksum" "$archive" | shasum -a 256 --check --status
mkdir -p "$distribution"
tar -xf "$archive" -C "$distribution"
print -r -- "$distribution"
