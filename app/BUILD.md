# Rebuilding v1.6.0

The sibling km003c-rust directory contains the reconstructed v0.4.0 helper
with the v1.4.4 changes applied. Its original handoff notes and patch describe
the reconstruction before this release. Build from the files as provided.

On a Mac with Xcode Command Line Tools and Rust 1.97 or newer, run these
commands from the app directory. Node.js is only needed for the smoke test.

    rustup target add aarch64-apple-darwin x86_64-apple-darwin
    node smoke.cjs
    node navigation.cjs
    INLINE=1 node smoke.cjs
    cc GraphTest.c -o /tmp/km003c-graph-test
    /tmp/km003c-graph-test ../android/app/src/test/resources/mac.csv
    bash build-mac.sh

The script creates a new folder with the ad hoc signed Universal app.
The distributed Linux cross-build retains the v1.4.4 USB executable and
launcher, with the native AppKit interface rebuilt for macOS 12 and newer.
The Mac build script compiles all three from source.
