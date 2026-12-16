#!/bin/bash
# Run on macOS with Xcode 26 or later and Rust 1.97+.
set -euo pipefail
if [[ "$(uname -m)" != arm64 ]]; then
    echo "Run this build natively on Apple Silicon." >&2
    exit 1
fi
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
sdk="$(xcrun --sdk macosx --show-sdk-version)"
if (( ${sdk%%.*} < 26 )); then
    echo "Select Xcode 26 or newer to build the Liquid Glass controls." >&2
    exit 1
fi
cd "$(dirname "$0")"
src=$PWD
cd ../km003c-rust
export MACOSX_DEPLOYMENT_TARGET=12.0
export CARGO_TARGET_DIR="$PWD/target"
cargo test --locked -p km003c-lib --lib -p km003c-cli --bin offline-log
cargo build --locked --release -p km003c-cli --bin offline-log --target aarch64-apple-darwin
dest=$(mktemp -d "$src/build.XXXXXX")
app="$dest/KM003C Offline Recordings.app"
bin="$app/Contents/MacOS"
res="$app/Contents/Resources"
mkdir -p "$bin" "$res"
cp target/aarch64-apple-darwin/release/offline-log "$bin/offline-log"
clang -O2 -arch arm64 -fobjc-arc -framework IOKit -framework AppKit -framework Foundation -framework CoreGraphics -framework QuartzCore -framework UniformTypeIdentifiers -framework JavaScriptCore "$src/Picker.m" -o "$bin/KM003COffline"
cp "$src/Info.plist" "$app/Contents/"
cp "$src/Native.js" "$res/"
(cd "$src" && bash compile-icon.sh "$res" "$dest/Icon.plist")
plutil -replace CFBundleIconName -string AppIcon "$app/Contents/Info.plist"
for lic in LICENSE-MIT LICENSE-APACHE; do cp "$lic" "$res/km003c-rs-$lic"; done
for exe in "$bin/offline-log" "$bin/KM003COffline"; do
    [[ "$(lipo -archs "$exe")" == arm64 ]] || { echo "Expected arm64 only: $exe" >&2; exit 1; }
done
for exe in "$bin/offline-log" "$app"; do codesign --force --sign - "$exe"; done
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$dest/KM003C-Offline-Recordings-Mac-v2.1.1.zip"
echo "$dest"
