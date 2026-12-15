#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
: "${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME to the NDK r27c directory}"
case "$(uname -s)" in
  Darwin) host=darwin-x86_64 ;;
  Linux) host=linux-x86_64 ;;
  *) echo 'Use macOS or Linux.' >&2; exit 1 ;;
esac
export PATH="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/$host/bin:$PATH"
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER=aarch64-linux-android30-clang
export CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS='-C link-arg=-Wl,-z,max-page-size=16384'
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/native/target}"
cargo build --locked --manifest-path native/Cargo.toml --target aarch64-linux-android --release
dest=app/src/main/jniLibs/arm64-v8a
mkdir -p "$dest"
cp "$CARGO_TARGET_DIR/aarch64-linux-android/release/libkmphone.so" "$dest/"
