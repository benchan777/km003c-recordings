# KM003C shared USB library and Mac helper

This is a **reconstructed, interface-compatible source tree**, based on
[upstream km003c-rs v0.4.0](https://github.com/okhsunrog/km003c-rs/tree/v0.4.0).
The temporary patched checkout that built the original v1.4.1 helper was not
retained. This is not claimed to be the exact checkout or to produce a
byte-identical executable.

The Mac helper lives in `km003c-cli/src/bin/offline_log.rs`. The Android
bridge lives in the sibling `android/native` directory. Both use
`km003c-lib/src/blocks.rs` for block reads, `error.rs` for transfer
deadlines and recovery codes, and `recording_json.rs` for raw JSON.
The original `km003c-mac-helper.patch` documents the early reconstruction.
Build the current source directly.

## Build on macOS

Use Rust 1.97 or later and the Apple command-line developer tools.

```sh
cargo test --locked -p km003c-lib --lib -p km003c-cli --bin offline-log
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
command. The CLI tests include a sample invocation. Both apps verify
the selected entry and download it in blocks of up to 159 samples. On a
timeout or a refused block read, they can retry once on a fresh connection.

The default decoder requires matching final counters. Both app export modes
preserve the signed readings and summary. A raw JSON export prompts for
review if the counters differ. Mac JavaScriptCore and Android Kotlin each
format the compatible CSV using the magnitudes of the stored counters and
the recording summary on the last row. Direct graphs use that same CSV.

The upstream license texts are included. No build outputs, SDKs, captured
measurements, or user credentials are included in this archive.
