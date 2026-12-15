# KM003C Mac app USB helper source

This is a **reconstructed, interface-compatible source tree**, based on
[upstream km003c-rs v0.4.0](https://github.com/okhsunrog/km003c-rs/tree/v0.4.0).
The temporary patched checkout that built the original v1.4.1 helper was not
retained. This is not claimed to be the exact checkout or to produce a
byte-identical executable.

The changes for the Mac app are in `km003c-cli/src/bin/offline_log.rs`,
`km003c-cli/Cargo.toml`, `Cargo.lock`, and the USB read deadline in
`km003c-lib/src/device.rs`. See `km003c-mac-helper.patch` for a diff against
the unchanged tag. The existing AppKit and JXA code remain separate.

## Build on macOS

Use Rust 1.97 or later and the Apple command-line developer tools.

```sh
cargo test --locked -p km003c-cli --bin offline-log
cargo build --locked --release -p km003c-cli --bin offline-log
./target/release/offline-log devices
```

This produces `target/release/offline-log` for the Mac running the build.
To create a Universal helper, build for both targets on a Mac:

```sh
rustup target add aarch64-apple-darwin x86_64-apple-darwin
cargo build --locked --release -p km003c-cli --bin offline-log --target aarch64-apple-darwin
cargo build --locked --release -p km003c-cli --bin offline-log --target x86_64-apple-darwin
lipo -create target/aarch64-apple-darwin/release/offline-log \
             target/x86_64-apple-darwin/release/offline-log -output offline-log
```

The app packages this executable at `Contents/MacOS/offline-log`. Re-sign
the app bundle if you build a new release; do not modify the delivered
signed app in place just to read the source.

## Verify with a meter

Connect the separately labeled USB HID/PC port and finish any recording.
Use `offline-log devices` to get the actual bus/address, then
`offline-log --usb-bus BUS --usb-address ADDRESS metadata --json`. Use the
catalog's filename, count and interval in the corresponding `download`
command; the smoke-test invocation is in the CLI tests. The app already
passes these fields and handles one bounded retry/refresh. The helper
checks that the entry still matches, reads it on the same USB connection,
and writes the JSON locally. The JXA workflow, not Rust, creates the
app-compatible CSV and integrates Wh/Ah.

The upstream license texts are included. No build outputs, SDKs, captured
measurements, or user credentials are included in this archive.
