# Rebuilding v1.4.4

The sibling km003c-rust directory contains the reconstructed v0.4.0 helper
with the v1.4.4 changes applied. Its original handoff notes and patch describe
the reconstruction before this release. Build from the files as provided.

On a Mac with Xcode Command Line Tools and Rust 1.97 or newer, run these
commands from the app directory. Node.js is only needed for the smoke test.

    rustup target add aarch64-apple-darwin x86_64-apple-darwin
    node smoke.cjs
    bash build-mac.sh

The script creates a new folder with the ad hoc signed Universal app.
The distributed Linux cross-build uses the existing v1.4.2 native launcher
and picker. The Mac script recompiles them from the included C and Objective-C.
No binary patching is required.
