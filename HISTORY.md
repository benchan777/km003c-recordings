# Release index

Reconstructed in archived build order. Each annotated tag identifies a platform milestone. Commit dates are import dates. Checksums refer to the original distributed ZIP or APK. See README for source coverage.

## Mac 1.0 · First Mac release

Browse recordings over USB and save compatible CSV or raw JSON files. The standalone Mac app includes the USB helper.

- Build 1 · `mac-v1.0`
- Partial · recovered app resources only
- `KM003C-Offline-Recordings-Mac.zip`
- SHA-256 `09f3ce0d36f5e3b706837b6bd0fbcff3f63f9bfe8409e2cd192dbccac7286b60`

## Mac 1.1 · Meter selection

Connected meters appear at launch. Choose which one to read or refresh the list after plugging in a device.

- Build 2 · `mac-v1.1`
- Partial · recovered app resources only
- `KM003C-Offline-Recordings-Mac-v1.1.zip`
- SHA-256 `6b7a68fa59fe61b168f14048dbc05d1a2fafec2321e250e8f8d6281622140f2c`

## Mac 1.1.1 · More reliable USB transfers

Export checks and downloads a recording over one connection, allows more time for transfers and retries a timeout once.

- Build 3 · `mac-v1.1.1`
- Partial · recovered app resources only
- `KM003C-Offline-Recordings-Mac-v1.1.1.zip`
- SHA-256 `c3659ce6bc864b1dec0f2f9662509e0d2aac9459961a5c467674516ff9f4c0eb`

## Mac 1.2 · Meter storage and export progress

Added Browse Storage, progress indicators and a manual interval option for recordings with incorrect timing.

- Build 4 · `mac-v1.2`
- Partial · recovered app resources only
- `KM003C-Offline-Recordings-Mac-v1.2.zip`
- SHA-256 `8a1af45d908a9590e2aea0ac2c5c941a0dd7aee7061378450b44b0a2f6bdf7da`

## Mac 1.2.1 · Export startup fix

Fixed a progress window error that could prevent CSV or raw JSON export from starting.

- Build 5 · `mac-v1.2.1`
- Partial · recovered app resources only
- `KM003C-Offline-Recordings-Mac-v1.2.1.zip`
- SHA-256 `239ad6fac23d41ef21b3aabeb8353252a92baad7d9336743971f6b843ea770b3`

## Mac 1.3 · Dedicated recording controls

Moved Refresh and Browse Storage out of the selection lists and into separate buttons. Added the POWER-Z app icon.

- Build 6 · `mac-v1.3`
- Partial · recovered app resources only
- `KM003C-Offline-Recordings-Mac-v1.3.zip`
- SHA-256 `3dbe8860fe3012c0c9425afe815824db47e5f624aae47e3f004d07f8580d24f7`

## Mac 1.4 · Resizable recording tables

Added scrollable tables and resizable windows. If the meter reorders recordings, export finds the file by name and asks before using changed readings or timing.

- Build 7 · `mac-v1.4`
- Partial · recovered app resources only
- `KM003C-Offline-Recordings-Mac-v1.4.zip`
- SHA-256 `ddf269b3261e6f2bf6143ef3acbd100848f6581f522c3cb5feb53523b0dbcfb8`

## Mac 1.4.1 · Fewer clicks after export

After saving, the app returns to the recording list and shows the filename and reading count there.

- Build 8 · `mac-v1.4.1`
- Handoff source · original USB helper checkout unavailable
- `KM003C-Offline-Recordings-Mac-v1.4.1.zip`
- SHA-256 `566981f23bfdf2bbe4cda677a84e87daa6f88c3c555007a51cc253d0ce11bbd0`

## Mac 1.4.2 · CSV export and error recovery

Completed recordings can export to CSV even when the meter’s final charge or energy differs from the last reading. Errors appear in the recording list so you can retry without dismissing a dialog.

- Build 9 · `mac-v1.4.2`
- Recovered UI and decoder · original helper checkout unavailable
- `KM003C-Offline-Recordings-Mac-v1.4.2.zip`
- SHA-256 `df6d903c809801ed62ce982dbc541fc0fe41ccae2b5224b6113dbcfe1ea690b6`

## Mac 1.4.3 · One USB helper for both formats

Moved the CSV fix into the Rust USB helper. CSV exports tolerate differences in final totals, while raw JSON still checks the meter’s counters.

- Build 10 · `mac-v1.4.3`
- Source archive · reconstructed Rust lineage
- `KM003C-Offline-Recordings-Mac-v1.4.3.zip`
- SHA-256 `1863549fcac9640e4a5cd90226e095454bf7076ff6b3184091dd9c583dcce386`

## Android 1.0.0 · First Android release

Connect a KM003C over USB-C, browse saved recordings and export compatible CSV or raw JSON. Save files in Downloads and share them with other apps.

- Build 1 · `android-v1.0.0`
- Source archive · reconstructed Rust lineage
- `KM003C-Android-1.0.0.apk`
- SHA-256 `e2de1dbcae659f1328752ab2b17fa23674df48baf58a1a547ed773d1708a838f`

## Mac 1.4.4 · Corrected sample timing

Fixed a mix-up between the sample limit and recording interval that could show 1-second readings as 10 seconds apart. Re-export affected recordings to correct their timestamps and totals.

- Build 11 · `mac-v1.4.4`
- Source archive · reconstructed Rust lineage
- `KM003C-Offline-Recordings-Mac-v1.4.4.zip`
- SHA-256 `0486875629ffa197d694430b390741d434943b99841d08275da987ccbececc39`

## Android 1.0.1 · Corrected sample timing

Fixed a mix-up between the sample limit and recording interval that could show 1-second readings as 10 seconds apart. Re-export affected recordings to correct their timestamps and totals.

- Build 2 · `android-v1.0.1`
- Source archive · reconstructed Rust lineage
- `KM003C-Android-1.0.1.apk`
- SHA-256 `c8fb66d02081bfa683817f54c49e495391e6429f31c0765211aa458e46ec676c`

## Mac 1.5.0 · A new look and an About page

Updated the meter and recording screens for light and dark mode. About shows version and build details. Browse Storage opens individual recording details.

- Build 12 · `mac-v1.5.0`
- Source archive · reconstructed Rust lineage
- `KM003C-Offline-Recordings-Mac-v1.5.0.zip`
- SHA-256 `ccee5fb9a50296da623d8998855ee6ee1306b06724a8d13486db88aae72424b8`

## Android 1.1.0 · Interactive CSV graphs

Open a saved CSV or view a graph after export. Drag to inspect exact readings, pinch to zoom and use two fingers to pan.

- Build 3 · `android-v1.1.0`
- Source archive · reconstructed Rust lineage
- `KM003C-Android-1.1.0.apk`
- SHA-256 `c8baa92d2876a7b5300e00f974069054e0fa628bd05223adf4874e2a7c70b87f`

## Android 1.1.1 · Automatic recording intervals

Removed the custom interval option. CSV timestamps and running totals use the interval saved by the meter.

- Build 4 · `android-v1.1.1`
- Android source snapshot · supporting files reconstructed
- `KM003C-Android-1.1.1.apk`
- SHA-256 `b347800ee19e46f8de4d4587c02781c492e607ebe36cefcda350184f55aee543`

## Mac 1.6.0 · Interactive CSV graphs

Open a CSV or view a graph after export. Hover for exact readings, scroll or pinch to zoom, and drag to pan. The app uses the recorded interval automatically and removes the manual override.

- Build 13 · `mac-v1.6.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.6.0.zip`
- SHA-256 `dc276add6bbc974b01431201aa3fefc3b13bc33d7d8c7e6ae23051d898b54c72`

## Android 1.2.0 · See small changes

The graph focuses on small variations even when a few readings fall far outside the usual range. Amber markers flag those readings. Full range brings them back into view.

- Build 5 · `android-v1.2.0`
- Android source snapshot · supporting files reconstructed
- `KM003C-Android-1.2.0.apk`
- SHA-256 `8fcf88747287c7a67447760096c0b52d45b689b92d366185136dc4d3d66de3e6`

## Mac 1.7.0 · Smoother navigation and exports

Navigation stays in one window. Exports run in the background with reading counts, time estimates and a Cancel button. Focused scaling makes small changes visible, with markers for readings outside the scale.

- Build 14 · `mac-v1.7.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.7.0.zip`
- SHA-256 `b54bdce473fbbe45fb0695f90794f512a5f628ade2969da59ee531ef827adda4`

## Mac 1.7.1 · Clearer progress during USB pauses

The progress bar updates in smaller steps. When the meter pauses, the export window shows how long it has been waiting for data.

- Build 15 · `mac-v1.7.1`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.7.1.zip`
- SHA-256 `b5638dee39b1e36be37075c4b9d60e5e12faf3121e4905d8ee43bd3ac72b0e99`

## Mac 1.8.0 · Compare six measurements

Plot multiple traces with independent scales and a shared cursor. Click a tile to toggle it, Option-click to isolate it or drag across the timeline to zoom.

- Build 16 · `mac-v1.8.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.8.0.zip`
- SHA-256 `68ff79414977a9cbc07d516cc359cd87a1b045d802ae2da34425fadf5d9a9f1d`

## Mac 1.8.1 · Graphs straight from the meter

View Graph opens a recording without saving a file. Save CSV keeps a copy without a second download. Tighter axis spacing leaves more room for the plot.

- Build 17 · `mac-v1.8.1`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.8.1.zip`
- SHA-256 `a59bfbbc127b4e8282bbfe6d44e986ce4df4a0482b5847c43134203ef99bd0fa`

## Android 1.3.0 · Graphs straight from the meter

View a recording without saving a file, then save the CSV without downloading it again. Compare up to six traces, hold a tile to isolate it and drag across the timeline to zoom. Downloads show progress and can be canceled.

- Build 6 · `android-v1.3.0`
- Android source snapshot · supporting files reconstructed
- `KM003C-Android-1.3.0.apk`
- SHA-256 `4351e260dc32ba9c3f29439d184ff23871f9902f4fd070ce286e5df91ae72b87`

## Mac 1.8.2 · Automatic USB detection

The device list updates when you connect or disconnect a meter. You can still inspect and save a loaded graph after unplugging.

- Build 18 · `mac-v1.8.2`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.8.2.zip`
- SHA-256 `bf3d90cc1bf8864c6ddaca40ebc021b9251c4fcd9b730225afbed3790cf8664b`

## Android 1.4.0 · More control over recordings

Added About, storage totals, recording details and the meter serial number. Choose where to save an export or open another CSV from the graph. The app refreshes a changed recording list and asks before using a new reading count or interval.

- Build 7 · `android-v1.4.0`
- Android source snapshot · supporting files reconstructed
- `KM003C-Android-1.4.0.apk`
- SHA-256 `11adab9b068969db9462f3d282962cd0e57707f40321978c325c95ae0bccbebc`

## Mac 1.9.0 · Storage totals and USB details

Browse Storage shows total recordings, readings and sample data, with sizes in bytes, KB or MB. About shows the Mac model and processor, USB status, meter serial number, USB identifiers, bus and address.

- Build 19 · `mac-v1.9.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.9.0.zip`
- SHA-256 `763d6eddfb79bdb9c663c07e315cbc11ffe84eb7a6bebf708c91281433a22031`

## Android 1.4.1 · Easier-to-read storage sizes

Browse storage now shows bytes, KB or MB for individual recordings and the combined total.

- Build 8 · `android-v1.4.1`
- Android source snapshot · supporting files reconstructed
- `KM003C-Android-1.4.1.apk`
- SHA-256 `47cb93b3463d933af320a93689e41d2ec7d13b90636baea7c21bd615440cb5a0`

## Mac 1.10.0 · Release history

Open What’s New in About to see what changed in every Mac release. The history is available offline, even without a meter.

- Build 20 · `mac-v1.10.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.10.0.zip`
- SHA-256 `b4a8add22dff50ecbc7129cae32a19b8250e7551de6db48787c67aa55b495950`

## Android 1.5.0 · Release history

Open What’s New in About to see what changed in each Android version. The history is available offline, even without a meter.

- Build 9 · `android-v1.5.0`
- Android source snapshot · supporting files reconstructed
- `KM003C-Android-1.5.0.apk`
- SHA-256 `a9c7de2c744ff95d97a6eb4e1c73e51c0b560d1ccc4c3ee1725732ba4f44810c`

## Mac 1.10.1 · Review raw JSON totals

If the final reading and meter summary disagree, compare both sets of counters and choose Save Raw JSON to keep them unchanged, or cancel. CSV exports still use the signed readings.

- Build 21 · `mac-v1.10.1`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.10.1.zip`
- SHA-256 `17d7133ed2af2d9eddeb4eef3a34abcbf0858eebdefc4f0f8a03aba47c5ed4fd`

## Mac 1.11.0 · Positive readings

CSV exports and graphs show the magnitude of each reading, including when you open older files. Timing and the calculation of energy and capacity are unchanged. Raw JSON keeps the original signs.

- Build 22 · `mac-v1.11.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.11.0.zip`
- SHA-256 `608a9e2b7b7ec668c4bb9b9f9cf84ea2b7331ebac33ccdfeed5821a36b3113ef`

## Android 1.6.0 · Positive readings

CSV exports and graphs show the magnitude of each reading, including when you open older files. Timing and the calculation of energy and capacity are unchanged. Raw JSON keeps the original signs.

- Build 10 · `android-v1.6.0`
- Partial · app source and viewer tests, supporting files carried forward
- `KM003C-Android-1.6.0.apk`
- SHA-256 `00107c71074a2ec4670011543ca5875efbb9c651ad4b0109a3d9e0a846b27ddc`

## Mac 1.12.0 · Meter energy and capacity

CSV exports and direct graphs use the meter’s stored Wh and Ah readings. The last row uses the recording summary when available. Export older recordings again to get these totals. Raw JSON keeps the original signs.

- Build 23 · `mac-v1.12.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.12.0.zip`
- SHA-256 `d4a5654b9f2c59c027b8b5ca94d3cb56408ac6364ac8f65f734903e942c7096e`

## Mac 1.12.1 · USB download timing

The app rechecks pending USB reads during exports and direct graph loading. This can shorten pauses near the end of a download if a completion notification is missed. The app still checks that every reading arrived.

- Build 24 · `mac-v1.12.1`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.12.1.zip`
- SHA-256 `847e27bfd22afa22a566b9b49da56ddf0f026796f13305e4023983942fde8dc1`

## Mac 1.12.2 · Export diagnostics

Added temporary timing diagnostics to investigate delays during USB transfers.

- Build 25 · `mac-v1.12.2`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.12.2.zip`
- SHA-256 `a4b125269d33029e11675904a4cbfe08971001e83f669e97512b7e40682b9b19`

## Mac 1.12.3 · Shorter USB waits

Exports and direct graphs request up to 159 readings at a time. If a block times out or the meter rejects the request, the app retries the full recording on a new connection.

- Build 26 · `mac-v1.12.3`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.12.3.zip`
- SHA-256 `6665c76b296acca0af9aabb164ed9108c0035f1e9973ad6a49568ddd1e8a75af`

## Mac 1.12.4 · Export cleanup

Removed the temporary transfer diagnostics. CSV, raw JSON and direct graphs still use the faster block downloads and show live progress.

- Build 27 · `mac-v1.12.4`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.12.4.zip`
- SHA-256 `01ec788913ce6300783f72c97a9ce9458bd0a5f478f9d56cfef7ce0d84baf102`

## Android 1.7.0 · Meter totals and faster downloads

CSV and graphs use the meter’s saved energy and capacity, with its summary on the last row. USB downloads use smaller blocks. If the last reading differs from the summary, you can review both before saving raw JSON.

- Build 11 · `android-v1.7.0`
- Partial · app source and viewer tests, supporting files carried forward
- `KM003C-Android-1.7.0.apk`
- SHA-256 `038f2ea69545e60cd97232b11a46109e92c35d36263a0d861e725513022f250c`

## Mac 1.12.5 · Simpler graph controls

The graph shows time and sample position without the step buttons. Hover to inspect a reading or use the arrow keys to move one sample at a time. Mac and Android now share the code for raw JSON exports and USB error handling.

- Build 28 · `mac-v1.12.5`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.12.5.zip`
- SHA-256 `9d44858bfbd99bf762fe402f2bd9a276bdf3e8009ef483e8c84f7b87d632f229`

## Android 1.7.1 · Simpler graph controls

The graph shows time and sample position without the step buttons. Tap or drag to inspect a reading. Android and Mac now share the code for raw JSON exports and USB error handling.

- Build 12 · `android-v1.7.1`
- Partial · app source and viewer tests, supporting files carried forward
- `KM003C-Android-1.7.1.apk`
- SHA-256 `5a898e591609f2e40bfe4213dea091ff6b5922e837eae75777f2474e395ed8de`

## Mac 1.13.0 · Graph time and visible span

Read elapsed time in hours, minutes and seconds in the graph and hover panel. The total duration changes to the visible span as you zoom or select a range.

- Build 29 · `mac-v1.13.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.13.0.zip`
- SHA-256 `5048bf96741e9c8688e770ee98f92ebaacbb56bc96bf497cf3df89fdcbdba745`

## Android 1.8.0 · Graph time and visible span

Read elapsed time in hours, minutes and seconds. The timeline shows the total duration, then the visible span as you zoom or adjust the selected range.

- Build 13 · `android-v1.8.0`
- Partial · app source and viewer tests, supporting files carried forward
- `KM003C-Android-1.8.0.apk`
- SHA-256 `57b85ca8a314724cf59b389b9d470ff3b0d4f54d283768774ae501dbebdb6178`

## Mac 1.13.1 · Visible time range

Start, End and Width update as you zoom or pan. Graph times are rounded to whole seconds. CSV timestamps keep their original precision.

- Build 30 · `mac-v1.13.1`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.13.1.zip`
- SHA-256 `373357d3e3670446f1496dc5f4f54d62efc1a27062b92e5bc272894f8f5b94a9`

## Android 1.8.1 · Visible time range

Start, End and Width update as you zoom or pan. Graph times are rounded to whole seconds. CSV timestamps keep their original precision.

- Build 14 · `android-v1.8.1`
- Partial · app source and viewer tests, supporting files carried forward
- `KM003C-Android-1.8.1.apk`
- SHA-256 `186e7e5a84104c257ee5b9fed8824c064829e1170334812438158bf7815cfeec`

## Mac 1.14.0 · Raw graphs and Wh recovery

Raw Graph reads stored samples directly. View Graph previews the CSV. Click the Wh reset button to inspect each likely restart. CSV carries the last saved Wh forward across resets. Energy used during gaps is unknown. This release requires Apple Silicon.

- Build 31 · `mac-v1.14.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.14.0.zip`
- SHA-256 `130351426c72f7fbd92a8a2c7b91a6085b6acf023500849b93ceee69dc7332bc`

## Android 1.9.0 · Raw graphs and Wh recovery

Raw graph reads the stored samples directly. Use View graph to preview the CSV. Both views let you jump to likely Wh resets. CSV adds the last saved Wh from each interrupted segment. Energy used during gaps is unknown.

- Build 15 · `android-v1.9.0`
- Partial · app source and viewer tests, supporting files carried forward
- `KM003C-Android-1.9.0.apk`
- SHA-256 `bf14b362c25e22dbccd555c6c3c956c08e978e665ac316f89f4e2fe0d23abae9`

## Mac 1.14.1 · Energy and charge in both directions

View Graph and CSV add the magnitude of signed Wh and Ah changes, even through zero. Abrupt jumps are skipped. Click the change button to inspect each break or reversal. Raw Graph and raw JSON stay unchanged.

- Build 32 · `mac-v1.14.1`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.14.1.zip`
- SHA-256 `d2aa353f2fe9d7350132bf95f892ed6566e8acdbf8c6334eb45e1a425b924082`

## Android 1.9.1 · Energy and charge in both directions

View graph and CSV add the magnitude of signed Wh and Ah changes, even through zero. Abrupt jumps are skipped. Jump to each change to compare with Raw graph. Raw JSON stays unchanged.

- Build 16 · `android-v1.9.1`
- Partial · app source and viewer tests, supporting files carried forward
- `KM003C-Android-1.9.1.apk`
- SHA-256 `bd3ef9bd410b14d2866160a3d8012d520c7badcf737c0928916f443055ef69c9`

## Mac 1.14.2 · Totals from stored samples

CSV and View Graph use the saved Wh and Ah through the last sample. Reset and reversal corrections still apply. Raw JSON preserves the separate meter summary without a mismatch prompt.

- Build 33 · `mac-v1.14.2`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.14.2.zip`
- SHA-256 `15bd1020ab88a334f10b003c7501c35975472d12e931c883e22868a0c964ec84`

## Android 1.9.2 · Totals from stored samples

CSV and View graph use the saved Wh and Ah through the last sample. Reset and reversal corrections still apply. Raw JSON preserves the separate meter summary without a mismatch prompt.

- Build 17 · `android-v1.9.2`
- Partial · app source and viewer tests, supporting files carried forward
- `KM003C-Android-1.9.2.apk`
- SHA-256 `7dd6eb4f19bb18e8aa1349ece29bf08037700691e8d11ebc3db3a54b642756ba`

## Mac 1.15.0 · Adjustable Y-axis limits

Choose Y-axis to set a minimum and maximum for each visible measurement or zoom vertically with − and +. Limits stay fixed while you explore the timeline. Use Auto All to restore automatic scaling.

- Build 34 · `mac-v1.15.0`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.15.0.zip`
- SHA-256 `5e91501f8dc67621c8c586b4bde54ca1f56ac70a2bfd65832d8a1da1b5aca9c4`

## Android 1.10.0 · Adjustable Y-axis limits

Set a separate minimum and maximum for each visible measurement or use − and + to zoom vertically. Limits stay fixed as you pan or zoom through time. Choose Auto all and Apply to restore automatic scaling.

- Build 18 · `android-v1.10.0`
- Partial · app source and viewer tests, supporting files carried forward
- `KM003C-Android-1.10.0.apk`
- SHA-256 `6c5ba1015d700a026d861526ad9e17d40501c2033090e81b2ebbef93f07b5813`

## Mac 1.15.1 · Compact graph controls

The Y-axis menu groups Edit Limits, Full Range and Restore Limits. Timeline zoom and Reset share a single control so the time readouts have more room.

- Build 35 · `mac-v1.15.1`
- Mac source snapshot · shared dependencies reconstructed
- `KM003C-Offline-Recordings-Mac-v1.15.1.zip`
- SHA-256 `629fa298f8a6a165eecac81627d0403b35c9514d71a7a0bf9da68cc4e5f1803e`

## Mac 1.16.0 · Automatic recording list

Opening the app or connecting a single KM003C loads its saved recordings. With multiple meters, choose one. Back to Devices keeps the picker open.

- Build 36 · `mac-v1.16.0`
- Current Mac source
- `KM003C-Offline-Recordings-Mac-v1.16.0.zip`
- SHA-256 `6a50b1d3f27253834ac709e190859fe10298aa9876b3d69eca29b2a88b75cecd`

## Android 1.11.0 · Compact graph controls

Use the Y-axis menu for limits and scale options. Timeline zoom and Reset sit together.

- Build 19 · `android-v1.11.0`
- App source snapshot · later build support and unit tests
- `KM003C-Android-1.11.0.apk`
- SHA-256 `d65dbca64f833b85b114ffb9eb3af12f6d524846d3d3c08730b80d3ee47f0e30`

## Android 2.0.0 · A new look for Android

The recordings screen follows your system colors. Tap a recording for graphs and exports. The dark viewer adds touch feedback and a Y-axis bottom sheet. Share from the save notification or the menu.

- Build 20 · `android-v2.0.0`
- Current Android source
- `KM003C-Android-2.0.0.apk`
- SHA-256 `2753dac31226629775a33cef87e4dce8589e1250e8d30af342fa4fae40a3ec30`

## Mac 2.0.0 · Liquid Glass and graph comparison

The unified toolbar brings together open, refresh, storage and export actions. Right-click a recording for export and graph options. Raw and Processed share one USB snapshot, selection and time range while retaining independent vertical scales. Updated native sheets, Y-axis popover and layered app icon.

- Build 37 · `mac-v2.0.0`
- Apple Silicon only, built with Xcode 27.2 on macOS. Liquid Glass requires macOS 26 or newer. Earlier supported systems use standard AppKit controls.
- `KM003C-Offline-Recordings-Mac-v2.0.0.zip`
- SHA-256 `b0cd70a0b3c671dc64a1dc93085acc27ccf9472e9407bbab8b5c78550d278405`

## Mac 2.0.1 · Compact toolbar

The unified toolbar uses smaller symbols and tighter spacing. On macOS 26 and later the graph background extends beneath the native Liquid Glass toolbar.

- Build 38 · `mac-v2.0.1`
- Apple Silicon only · macOS 12 or newer
- `KM003C-Offline-Recordings-Mac-v2.0.1.zip`
- SHA-256 `8e08228b7f50d074aec4df6e90faf08c55e0ce61a221c14c4fea159c5d03bc41`

## Android 2.1.0 · Android 17 support

The app targets Android 17 and uses the updated Kotlin, Compose, Material 3 and Rust USB libraries. Automated graph tests cover Android 14 and 17.

- Build 21 · `android-v2.1.0`
- ARM64 · Android 11 or newer
- `KM003C-Android-2.1.0.apk`
- SHA-256 `67fd38fab6c9952156c31ddaec1a8464914a4d25be8bdc4dc903621501843a24`

## Android 2.1.1 · Graph and export improvements

Processed graphs use sample fields directly. Zooming reuses trace buffers. Custom exports can recover after process loss in the file picker. USB disconnects stop active reads. Prolonged zero dropouts that rebound near the previous counter are bridged and marked uncertain.

- Build 22 · `android-v2.1.1`
- ARM64 · Android 11 or newer
- `KM003C-Android-2.1.1.apk`
- SHA-256 `490f8d4ae7e9b8524280e3277eb87b4785011877d5c26ccf38d5d945dfa3d802`

## Mac 2.0.2 · Counter dropout recovery

Prolonged zero readings that rebound near the previous level are bridged in processed graphs and CSV. Both views mark uncertain corrections.

- Build 39 · `mac-v2.0.2`
- Apple Silicon only · macOS 12 or newer
- `KM003C-Offline-Recordings-Mac-v2.0.2.zip`
- SHA-256 `710375370ce2dbdba95b6f91238efbcbe2b6c575bfb4cbb40519a9ce28245f67`

## Android 2.2.0 · Raw and processed comparison

Switch graph modes using the same meter download. Both views share the current sample and time range and remember separate Y-axis settings. Save CSV always exports processed values.

- Build 23 · `android-v2.2.0`
- ARM64 · Android 11 or newer
- `KM003C-Android-2.2.0.apk`
- SHA-256 `5345bdccf4d3da6bbbc49a261ca8ff4f7e0f3e633ba1c101c26b58b057f82913`

## Mac 2.0.3 · Separate window sizes

The recordings list and graph viewer remember separate sizes. Back restores the previous browsing window. Smaller symbols leave more space inside the compact toolbar.

- Build 40 · `mac-v2.0.3`
- Apple Silicon only · macOS 12 or newer
- `KM003C-Offline-Recordings-Mac-v2.0.3.zip`
- SHA-256 `60079ecf75de8164c530eab1fc15156107b261d1fb976872382b020401e7cb39`

## Mac 2.1.0 · New connection and recordings screens

The start screen adds a meter illustration and a shortcut for opening saved CSVs. The connected view shows the serial number, recording count and sample size. Recordings are listed by descending number.

- Build 41 · `mac-v2.1.0`
- Apple Silicon only · macOS 12 or newer
- `KM003C-Offline-Recordings-Mac-v2.1.0.zip`
- SHA-256 `e3c7184b84d5d393fd8f68b265edc9dbd5dea3ffd75d2edee0ad722d4b9c6cee`

## Android 2.2.1 · Recordings at a glance

Recordings appear in descending numerical order. Each card shows its sampling interval and the connected meter shows the combined size of all sample data.

- Build 24 · `android-v2.2.1`
- ARM64 · Android 11 or newer
- `KM003C-Android-2.2.1.apk`
- SHA-256 `5a3bec8e70c8007a20b37baa17cbf885892283ecbfe2c1d291f226cac64c0c43`

## Mac 2.1.1 · Blue accents and connection button fix

The start screen and recordings list use Android-inspired blues in light and dark mode. Check Connection handles Return without a rectangular default button highlight.

- Build 42 · `mac-v2.1.1`
- Apple Silicon only · macOS 12 or newer
- `KM003C-Offline-Recordings-Mac-v2.1.1.zip`
- SHA-256 `b46467cba0651ad138365e598f50811a0cae5be658f358601c9aa007a799c8c3`

## Android 2.2.2 · Smaller APK

Compressed bytecode and native libraries, English resource filtering and a size-optimized USB library reduce the signed APK from 3,890,936 to 1,822,456 bytes. Android extracts native libraries at install time.

- Build 25 · `android-v2.2.2`
- ARM64 · Android 11 or newer
- `KM003C-Android-2.2.2.apk`
- SHA-256 `afdd0ff4d16b289f68af97a0d419a46f49827e1d945633d96f3973c2cdc214a8`

## Mac 2.1.2 · Smaller Apple Silicon app

Size optimization, link-time optimization and a smaller icon catalog reduce the app bundle from 4,454,661 to 2,925,221 bytes.

- Build 43 · `mac-v2.1.2`
- Apple Silicon only · macOS 12 or newer
- `KM003C-Offline-Recordings-Mac-v2.1.2.zip`
- SHA-256 `cc717a8b5f9050fcec59079e892792a04e0672ab2b862859b39347db58cfc0b6`

## Mac 2.1.3 · Compact recordings and charcoal graphs

Single meters open directly to the recordings list. The window trims unused space, avoids automatic button focus and uses charcoal graph backgrounds.

- Build 44 · `mac-v2.1.3`
- Apple Silicon only · macOS 12 or newer
- `KM003C-Offline-Recordings-Mac-v2.1.3.zip`
- SHA-256 `86db43757491a49434a42b947a9f8fa74c096af3f6e533ecdad2e539631fd73a`

## Android 2.2.3 · Clearer graphs and recordings

The graph and Y-axis editor use charcoal backgrounds with blue controls. Power tiles show up to six significant digits without changing exported values. Open CSV sits beside Refresh in the top bar.

- Build 26 · `android-v2.2.3`
- ARM64 · Android 11 or newer
- `KM003C-Android-2.2.3.apk`
- SHA-256 `37067cb2ddbf7260cdb62d8611f9a82ebe70685f604de46ede6eadce2dd63327`

## Android 2.2.4 · Larger graph labels

Time labels, measurement values and units along the graph axes are slightly larger in portrait and landscape.

- Build 27 · `android-v2.2.4`
- ARM64 · Android 11 or newer
- `KM003C-Android-2.2.4.apk`
- SHA-256 `d5850fb6d73def02c80e9f75ac5dfeca8a2311eb03d2ce344e4790eea4c293f6`

## Mac 2.2.0 · Adaptive graph scales

Adaptive Auto and navigator scales, Precision and Zero-based options, optional smoothing, timestamp gap detection, cached overview paths and simpler grid labels.

- Build 45 · `mac-v2.2.0`
- Apple Silicon only · macOS 12 or newer
- `KM003C-Offline-Recordings-Mac-v2.2.0.zip`
- SHA-256 `ce7c101eed85f5d581f5f0b998d00ee4ef56728f3993787fb928e83dba5207be`

## Android 2.3.0 · Adaptive graph scales

Adaptive Auto and navigator scales, Precision and Zero-based options, optional smoothing, timestamp gap detection, cached overview paths and simpler grid labels.

- Build 28 · `android-v2.3.0`
- ARM64 · Android 11 or newer
- `KM003C-Android-2.3.0.apk`
- SHA-256 `6273fd3ad8f3bf5c2d49303eb228bdc2909e6ca66ca61e001608c3e02a6bf570`
