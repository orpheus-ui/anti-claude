#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/clang-cache"
mkdir -p .build/cache .build/clang-cache
swift build --disable-sandbox --cache-path .build/cache
# Some Command Line Tools toolchains omit the Swift Testing plugin search path
# when compiling a test target with multiple source files.
compiler_path=$(xcrun --find swiftc)
testing_plugins="${compiler_path:h:h}/lib/swift/host/plugins/testing"
testing_flags=()
if [[ -d "$testing_plugins" ]]; then
    testing_flags=(-Xswiftc -plugin-path -Xswiftc "$testing_plugins")
fi
swift test --disable-sandbox --cache-path .build/cache "${testing_flags[@]}"
xcrun clang -Wall -Wextra -Werror -I Sources/CBoundHTTPS/include Scripts/check-bound-https.c -lcurl -o .build/check-bound-https
.build/check-bound-https
bin_path=$(swift build --disable-sandbox --cache-path .build/cache --show-bin-path)
python3 Scripts/test-native-bridge.py "$bin_path"
node --test Tests/BrowserExtensionTests/*.test.cjs
python3 Scripts/validate-project.py
