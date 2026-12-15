# KM003C Recordings

Browse saved POWER-Z KM003C recordings over USB, compare stored readings with corrected graphs, and export CSV or raw JSON. Connect the meter through its HID/PC port.

| Platform | Version at import | Source and build instructions |
| --- | --- | --- |
| macOS 12+ on Apple Silicon | 1.16.0 (36) | [AppKit and JavaScript](app/) · [Build](app/BUILD.md) |
| Android 11+ on ARM64 with USB host support | 2.0.0 (20) | [Kotlin and Compose](android/) · [Build and tests](android/README.md) |
| Shared protocol | km003c-rs 0.4.0 derivative | [Rust library and helper](km003c-rust/READ-ME-FIRST.md) · [Android bridge](android/native/) |

Keep core features and export results consistent across platforms. Use native controls and navigation on each platform. Build the Mac app and helper for Apple Silicon only.

## Data handling

The raw graph reads stored samples directly. Raw JSON preserves signed counters and the separate recording summary. CSV and the normal graph use positive magnitudes and sample-level Wh and Ah with corrections for counter breaks and reversals. The summary does not override the final sample. Measurements during power loss cannot be recovered. See the [Mac usage notes](app/README.txt) and [Android guide](android/README.md).

## History

[HISTORY.md](HISTORY.md) indexes 36 Mac and 20 Android releases with summaries, original package hashes, build numbers, and recovery notes. Use the annotated tags to inspect a milestone or compare two versions.

```sh
git tag --list 'mac-v*' --sort=version:refname
git log --oneline -- android/
git diff mac-v1.15.1 mac-v1.16.0 -- app/
git diff android-v1.11.0 android-v2.0.0 -- android/
```

The original project was distributed as archives. This backfill reconstructs release milestones, not individual development commits. Import timestamps and authorship describe the import. The order within each platform follows build numbers. Cross-platform ordering uses the available package chronology.

- [Early prototypes](history/prototypes/) are preserved for reference. Use the current build instructions above.
- Mac 1.0 through 1.4 contain recovered package resources. The 1.4.1 handoff supplied additional UI source. The original USB helper checkout was lost. Its reconstructed Rust source was introduced before 1.4.3.
- Later milestones use source archives and working snapshots. Some supporting files, tests, Rust dependencies and Gradle metadata were carried forward or reconstructed from nearby versions. A tag documents the named platform only. Historical trees are not guaranteed to build or reproduce the original binary.
- The latest tree contains both current source projects. Generated binaries, personal meter exports, logs, conversations and private signing material are excluded. Sample serial numbers in tests have been anonymized. The synthetic CSV fixtures and upstream Rust test captures are retained.

## Development

Run the portable smoke tests from the repository root with Node.js, a C compiler and Rust installed.

```sh
node app/navigation.cjs
node app/smoke.cjs
cargo test --locked --manifest-path km003c-rust/Cargo.toml -p km003c-lib --lib -p km003c-cli --bin offline-log
```

Rebuild the Android native library with `android/build-native.sh` before packaging. Use the original signing key outside the repository for in-place Android updates. Record future changes in normal Git commits, update the platform release notes and version, then tag the tested commit with the platform prefix. Keep personal USB captures and signing keys out of Git.

The Rust project retains its upstream [MIT](km003c-rust/LICENSE-MIT) and [Apache 2.0](km003c-rust/LICENSE-APACHE) licenses.
