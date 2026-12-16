KM003C Offline Recordings for Mac 2.1.2

1. Unzip the download and open KM003C Offline Recordings.app in Finder.
2. Use a USB data cable from the Mac to the meter's separate HID/PC port.
   Finish the active session on the meter and quit PowerScope or other meter apps.
3. Recordings are listed by descending recording number. They open automatically when one meter is detected. With multiple
   meters, select a meter and click List Recordings.
4. Select a recording, open Export in the toolbar, choose CSV or raw JSON and pick where to
   save it. Use the Back arrow to switch back to the meter picker.

Resize the recordings list and graph independently. The graph starts at
1280 by 820 points, limited by the available display. Back restores the
list window. The app remembers each size across launches.

Choose Y-axis > Edit Limits to set both limits for a visible measurement. Use + or − to zoom
vertically. Time zoom and pan preserve the chosen limits. Full Range temporarily
shows all readings. Restore Limits returns to the custom limits. Auto All resets all
measurements. These settings apply only to the open graph and leave exports unchanged.

Right-click a row for export and graph actions. Switch between Raw and Processed
without reading the meter again. The original stays in memory until you leave the graph.
Choose Raw Graph to inspect the stored samples including any Wh drops.
View Graph previews the exported CSV. Click the change button to visit
each likely counter break or reversal. Uncertain Wh/Ah marks abrupt jumps
or at least three zero readings followed by a return within 5% of the old
level. Compare Raw and Processed at the same sample. Save CSV from either view and open the file to verify
the result. Opening an existing CSV does not apply further corrections. Hover for exact values
or press the left and right arrow keys to move one sample at a time.
Saving from the raw view converts those same samples without another download.
Raw JSON keeps the separate meter summary as metadata, even when it
differs from the last stored sample.

USB support is bundled. There is no browser, Python, Rust, driver, or separate
helper installation. The app only lists and reads stored measurements. It
does not write settings, erase recordings, flash firmware, or send your data
to a server. Raw JSON preserves the original signed device counters. Compatible
CSV and both graphs use positive magnitudes. Raw Graph keeps the last sample.
CSV adds the magnitude of each signed change in Wh and Ah, counting both
directions even when the counter crosses zero. A likely restart adds the
new segment to the previous total. An abrupt counter jump without a known
baseline contributes zero for that interval. Every row, including the last, uses
the sample counters. The meter summary has no effect on CSV or View Graph. Changes to the counters
between stored readings cannot always be recovered.

This build requires Apple Silicon and macOS 12 or later. It is
ad hoc signed and has no Apple notarization. Apple explains first-launch checks at:
https://support.apple.com/en-us/102445
Never disable Gatekeeper or other Mac security features.

USB support: offline-log from km003c-rs v0.4.0 with device selection added.
https://github.com/okhsunrog/km003c-rs/tree/v0.4.0
The two upstream license texts are included in the app's Resources.

Earlier releases

The following notes describe behavior at the time of release. The current
version uses the recorded interval automatically.

v1.1.1: Export checks and reads the recording on one connection, gives USB
transfers more time, retries one transport timeout, and identifies the failed step.

Version 1.2:
- Browse Meter Storage opens the recording catalog and its metadata. The USB API
  does not expose a mountable filesystem or unlisted directories.
- Compatible CSV compares the reported interval against stored counters when
  there is enough stable data. If they disagree, choose the known interval.
  CSV with Custom Interval allows direct entry (in seconds); for A02, use 1.
- USB download uses an indeterminate bar (the helper does not report bytes).
  CSV conversion reports readings processed, followed by Saving the file.

Version 1.2.1 fixes a macOS object-bridging error in the progress window
that could occur before CSV or raw JSON export began.

Version 1.3 separates actions from selections: Refresh is a button on the
meter screen, and Browse Storage is a button on the recordings screen.
The app icon uses the POWER-Z logo for identification. This is an
unofficial utility and is not affiliated with ChargerLAB or POWER-Z.

Logo source: https://www.power-z.com/ (site icon).

Version 1.4 shows the meter and recording catalogs in resizable, scrollable
Mac windows with close, minimize, and fullscreen controls. Refresh, export,
and storage are separate buttons. When the meter reorders its catalog, export
refreshes it and finds the selected file by name. If its metadata changed,
the app asks before exporting the newer snapshot.

Version 1.4.1 returns directly to Saved Recordings after an export.
The window shows the saved filename and reading count inline instead of
opening a separate confirmation dialog. No click is required.

Version 1.4.2 uses a separate copy of the bundled USB helper for both CSV
formats. This copy skips the final charge and energy comparison in the
recording decoder. CSV uses only the readings received, so its calculated
totals can differ from the meter summary. No rows are added to force a match.
The recording name, interval, sample count and row order checks still apply.
Raw JSON continues to use the original strict decoder.

Export failures now appear in Saved Recordings. Retry with Export or choose
Back to Devices to refresh the catalog. The app no longer dismisses the list
and rescans USB after a failed export.

Version 1.4.3 replaces the two USB executables with one built from the
reconstructed km003c-rs source. Both CSV options pass --for-csv while
requesting JSON for conversion. The helper skips only the final charge and
energy comparison for these exports. Raw JSON still checks both totals.
The v1.4.2 inline error display and retry behavior remain in place.

Version 1.4.4 reads the sample interval in seconds from the recording header
at byte 0x11. The sample limit at 0x14 is a separate value. The recordings
list shows seconds. Raw JSON keeps interval_ms in milliseconds and adds
max_samples and completion_marker. Compatible CSV still checks for conflicting
counter evidence, and CSV with Custom Interval still allows an override.

If you exported a one-second log with 10,000 ms between CSV rows, re-export it
using Compatible CSV. Files saved with the correct custom interval are fine.

Version 1.5.0 (build 12)
Choose About in the upper right or use the application menu. Copy Details
includes the installed version, build, macOS version and USB library.
The window follows the Mac's light or dark appearance. Select an export
format beside Export. Duration is the span from the first sample to the
last. Browse Storage and double-click a recording to inspect its metadata.
The USB protocol and CSV calculations are unchanged from 1.4.4.

Version 1.11.0 shows absolute values for CSV measurements and graphs. The app calculates Wh and Ah with the original signs before formatting the results. Raw JSON keeps the original signs.

Version 1.12.0 uses the stored energy and capacity counters for new CSV exports
and direct graphs. Export older recordings again to use the meter totals.

Version 1.12.3 reads up to 159 samples per request during a Mac transfer.
After a multi-block read the app checks the catalog entry again before
decoding. If a block times out or the meter refuses the request, the app
discards the incomplete transfer and tries once with a single request.

Version 1.12.4 removes temporary transfer diagnostics. Progress is still shown during downloads.

Version 1.12.5 removes the on-screen step buttons. The time and sample
number remain visible. Both apps share raw JSON export and USB error handling.

Version 1.13.0 shows elapsed time and fractional seconds in the graph.
Total duration changes to Visible span when zoomed in. This measures the
time between the plot edges. CSV timestamps remain in milliseconds.

Version 1.13.1 shows Start, End and Width for the visible time range.
The graph displays whole seconds. Selection and CSV export still use the
original timestamps.
