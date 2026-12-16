# KM003C Recordings for Android 2.3.0

An independent offline companion to KM003C Offline Recordings for Mac.
Requires an ARM64 Android device with USB host support running Android 11 or later.
The app uses the Rust protocol library in the adjacent km003c-rust directory.
The Android build opens the USB file descriptor granted by UsbManager and
claims only vendor interface 0. It has no internet or broad storage permission.

Choose Y-axis > Edit limits to set both limits for a visible measurement. Use + or − to zoom
vertically. Time zoom and pan preserve the chosen limits. Full Range temporarily
shows all readings. Restore limits returns to the custom limits. Auto All resets all
measurements. These settings apply only to the open graph and leave exports unchanged.

## Release history

Open More options > About, then What’s New. The Android release summaries are bundled with the app.

## On your phone

Recordings appear in descending numerical order. Each card shows the sampling interval. The connected meter shows the combined size of the sample data alongside the recording count.

1. Install the signed APK. If Android prompts you, allow installation from
   the browser or file manager you used. You can switch off this permission
   again after installation.
2. Finish any recording. Connect a USB-C data cable from the phone to the
   KM003C port marked HID/PC. The other connectors are for the power path.
3. Open KM003C Recordings. Grant access for this USB connection. If the app
   is already open, tap Refresh if needed. Connect only one KM003C at a time.
   The connection panel shows its serial number when available. Tap the
   overflow menu for About, or Storage for sample limits, sample span,
   meter duration and combined sample size. Sizes use decimal KB and MB
   (1 KB = 1,000 bytes and 1 MB = 1,000,000 bytes).
4. Tap a recording. Use View raw graph for the stored samples or View graph for the CSV preview. During the
   transfer, you can see the number of readings received and cancel.
   Tap Jump to change to inspect counter breaks and reversals. Raw graph
   uses the original samples in memory. View graph builds the same fields as
   the CSV writer directly from the samples. Neither graph creates a CSV until you save.
   An uncertain Wh/Ah marker identifies an abrupt jump or a prolonged zero
   dropout that returns within 5% of the old level after at least three zeros.
   Switch between Raw and Processed to compare the same sample and time range.
   Each view remembers its own vertical limits until you close the graph.
   Save CSV always writes processed values, even from Raw. Both views use the
   original download in memory, so the meter can be unplugged. Imported CSV
   files have no raw data and do not offer the switch.
5. For an immediate file export, tap a recording and choose Save CSV or
   Save raw JSON. Save to Downloads writes to Downloads / KM003C. Choose location
   temporarily stages a private copy in app cache while the system file picker
   is open. This lets Android restore an interrupted export. The app deletes the
   copy after saving or cancelling and removes abandoned copies older than 24
   hours at startup. If Android clears cache, export again. Both destinations also
   work from Save CSV in the graph. Tap Share after saving, or More options > Share last export.

CSV and graphs show positive magnitudes. Older files stay unchanged on disk.
CSV uses the Mac seven-column format and requires a valid saved interval.
CSV and View graph use only the saved sample counters, including on the last
row. Both count energy and charge in either direction. Resets keep
the previous total. A large counter jump without a known baseline contributes
zero for that interval. Gaps may contain unrecorded energy. Raw graph shows
the original counter magnitudes. Open CSV shows the file without further
corrections.
Raw JSON keeps the signed original values and the separate meter summary.
Differences between the summary and the last sample do not interrupt export.

Downloads use blocks of up to 159 samples and check the recording again
after a multi-block read. On timeout or block refusal the app can retry the
full recording on a fresh connection. A disconnect stops the current read.
Reconnect and grant access to reload the list, then reselect the recording.
The meter is read-only. This app has no live recording or deletion action.

If the meter is missing, unlock the phone, check the HID/PC port, try
another data cable, and close any other USB meter app. If the selected
recording changes, the app refreshes the list and asks before using a new
sample count or interval. If the name is missing or duplicated, reselect. Stay in
the app until saving completes.

## Build

Use JDK 21, Android SDK platform 37.2, Build Tools 37.0.0, NDK r30
(30.0.16248370) and Rust 1.100.1. Set ANDROID_HOME to the SDK directory
and ANDROID_NDK_HOME to the installed NDK. The Gradle 9.9.4 wrapper
verifies the distribution checksum. The app uses the Android Gradle
plugin’s built-in Kotlin support and targets API 37 with Java 17 bytecode.

From the android directory, run

    rustup target add aarch64-linux-android
    cargo test --locked --manifest-path native/Cargo.toml --lib
    ./build-native.sh
    ./gradlew testDebugUnitTest assembleRelease

For the standalone APK, Gradle compresses DEX and ARM64 libraries and filters
resources to English and the default fallback. Android extracts native libraries
on installation. The Rust release profile uses size optimization, full link-time
optimization and a single code generation unit. Keep 16 KB ELF alignment when
changing the native build. Compare signed APKs for download size and measure
installed storage separately on the device.

The unsigned APK is in app/build/outputs/apk/release. Sign it with your own
key using apksigner. The distributed APK uses a separate signing key, which
is excluded from this source archive. Android requires the original key and
a higher versionCode for an in-place upgrade. No generated native libraries
or build directories are needed in the source archive.

The tests use two synthetic CSV files. The older mac.csv tests imports of
signed data. The mac-counters.csv fixture checks exports and direct graphs
against the Mac converter with stored energy and capacity counters.
The native tests use captured metadata from km003c-rs and synthetic samples. The Rust workspace includes its original licenses.

## Compatibility with files from before 1.0.1

Recording intervals now come from header byte 0x11 in seconds. The value at
0x14 is the sample limit. Existing exports are unchanged. Re-export recordings
whose CSV timestamps used an incorrect step. Raw JSON retains interval_ms
and the legacy metadata word and adds max_samples and completion_marker.

## Viewing recordings and CSV files

Tap More options > View last CSV, or tap Open CSV on the main screen
and choose a file from Downloads / KM003C or another document provider.
Tap Open CSV within the graph to switch files. Canceling or selecting an
invalid file leaves the original graph open.
The meter can be disconnected. The viewer reads the seven columns of a
Compatible CSV from either the Android or Mac app. Raw JSON is not supported.
The viewer uses the file's timestamps, including custom intervals, as written.

- The chart opens on the highest power reading. Tap or drag across the chart
  to select the nearest sample by time. The elapsed time and sample number
  update as you move your finger.
- Pinch to zoom and move two fingers together to pan. The plus and minus
  buttons zoom around the selected reading. Reset shows the full time range.
- Tap tiles to show or hide any of the six traces. Long-press a tile
  to isolate it and long-press again to restore the previous selection.
  The app remembers your selection. Drag across the small timeline to
  zoom in. Drag the highlighted window to move it, or drag its edges
  to adjust it. Tap Full range to include readings marked off scale.
  All six readouts come from the same row and preserve its decimal precision.
  The vertical scale adjusts to the visible readings. The horizontal scale
  shows elapsed time. The graph rounds time labels to whole seconds.
  Start and End mark the edges of the visible range. Width shows how
  much time the range covers. These values update while zooming and
  panning. The exact timestamps still drive touch selection.
  CSV files keep the original timestamps in milliseconds.
- Up to 65,535 samples per recording are supported. The viewer also checks
  file size, row length and increasing timestamps. It never writes to the CSV.

### Optional touch test

Run the following from the Android directory to exercise the Compose
viewer with synthetic data under Robolectric on API 34 and API 37. The first run downloads
Android test images. The test saves full and zoomed views in
app/build/graph-screens.

    ./gradlew -PgraphUiTest testDebugUnitTest --tests '*ViewerTest'
