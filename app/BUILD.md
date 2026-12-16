# Rebuilding v2.1.2

The sibling km003c-rust directory contains the reconstructed v0.4.0 helper
with the CSV, interval and progress changes applied. Its original handoff notes and patch describe
the reconstruction before this release. Build from the files as provided.

Build only for Apple Silicon (arm64). Both the app and USB helper must be arm64 only.

On an Apple Silicon Mac with Xcode 26 or newer (macOS SDK 26+) and Rust 1.97 or newer, run these
commands from the app directory. Node.js is only needed for the smoke test.

    rustup target add aarch64-apple-darwin
    node smoke.cjs
    node navigation.cjs
    cc GraphTest.c -o /tmp/km003c-graph-test
    /tmp/km003c-graph-test ../android/app/src/test/resources/mac.csv
    cc ChartTest.c -o /tmp/km003c-chart-test
    /tmp/km003c-chart-test ../android/app/src/test/resources/mac.csv
    cc ProgressTest.c -o /tmp/km003c-progress-test
    /tmp/km003c-progress-test
    bash build-mac.sh

The script creates a new folder with the ad hoc signed arm64 app.
The app uses one AppKit process and runs the bundled offline-log helper
on a background queue. The target is macOS 12 or newer.

The build uses size optimization and link-time optimization for the app and
the USB helper. The Rust profile overrides apply only to this helper build.
Xcode compiles the layered icon and the Finder fallback together. The ZIP
uses maximum Deflate compression and contains only the signed app bundle.
