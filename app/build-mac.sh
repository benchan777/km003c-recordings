#!/bin/bash
# Run on macOS with Xcode Command Line Tools and Rust 1.97+.
set -euo pipefail
cd "$(dirname "$0")"
src=$PWD
cd ../km003c-rust
export MACOSX_DEPLOYMENT_TARGET=12.0
export CARGO_TARGET_DIR="$PWD/target"
cargo test --locked -p km003c-lib --lib -p km003c-cli --bin offline-log
cargo build --locked --release -p km003c-cli --bin offline-log --target aarch64-apple-darwin --target x86_64-apple-darwin
dest=$(mktemp -d "$src/build.XXXXXX")
app="$dest/KM003C Offline Recordings.app"
bin="$app/Contents/MacOS"
res="$app/Contents/Resources"
mkdir -p "$bin" "$res"
lipo -create target/{aarch64,x86_64}-apple-darwin/release/offline-log -output "$bin/offline-log"
clang -O2 -arch arm64 -arch x86_64 "$src/launch.c" -o "$bin/KM003COffline"
clang -O2 -arch arm64 -arch x86_64 -fobjc-arc -framework AppKit -framework Foundation -framework QuartzCore -framework UniformTypeIdentifiers "$src/Picker.m" -o "$bin/recordings-ui"
cp "$src/Info.plist" "$app/Contents/"
cp "$src/Native.js" "$src/AppIcon.icns" "$res/"
for lic in LICENSE-MIT LICENSE-APACHE; do cp "$lic" "$res/km003c-rs-$lic"; done
for exe in "$bin/offline-log" "$bin/recordings-ui" "$app"; do codesign --force --sign - "$exe"; done
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$dest/KM003C-Offline-Recordings-Mac-v1.6.0.zip"
echo "$dest"
