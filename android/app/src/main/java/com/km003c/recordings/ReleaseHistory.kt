package com.km003c.recordings

internal data class Release(
    val version: String,
    val build: Int,
    val title: String,
    val summary: String,
)

// Newest first. Keep these entries specific to the Android app.
internal val androidReleases =
    listOf(
        Release(
            "2.3.0",
            28,
            "Adaptive graph scales",
            "Choose Auto, Precision, Full range, Zero-based or custom limits. Smooth lines averages instantaneous readings only. The overview keeps peaks and shows timestamp gaps.",
        ),
        Release(
            "2.2.4",
            27,
            "Larger graph labels",
            "Time labels, measurement values and units along the graph axes are slightly larger in portrait and landscape.",
        ),
        Release(
            "2.2.3",
            26,
            "Clearer graphs and recordings",
            "Graphs use charcoal backgrounds and blue controls. Power tiles show up to six significant digits without changing exports. Open CSV moves to the top bar so every recording stays visible.",
        ),
        Release(
            "2.2.2",
            25,
            "Smaller download",
            "The APK compresses app code and libraries, includes English resources and uses a smaller USB library. Graphs and export formats are unchanged.",
        ),
        Release(
            "2.2.1",
            24,
            "Recordings at a glance",
            "Higher recording numbers appear first. See the sampling interval on each card and the combined sample size beside the recording count.",
        ),
        Release(
            "2.2.0",
            23,
            "Compare raw and processed readings",
            "Switch between Raw and Processed at the same sample without another USB transfer. Each view keeps its own Y-axis limits. Save CSV exports processed readings from either view.",
        ),
        Release(
            "2.1.1",
            22,
            "Faster graphs and safer exports",
            "Graphs prepare readings directly and create CSV only on save. Improved zoom performance, recovery after USB disconnects and file picker interruptions, and detection of prolonged counter dropouts. Uncertain corrections are marked in the graph.",
        ),
        Release(
            "2.1.0",
            21,
            "Android 17 support",
            "Updated Android, Compose, Material 3 and USB libraries. Android 11 and newer remain supported on ARM64 devices with USB host mode.",
        ),
        Release(
            "2.0.0",
            20,
            "A new look for Android",
            "The recordings screen follows your system colors. Tap a recording for graphs and exports. The dark viewer adds touch feedback and a Y-axis bottom sheet. Share from the save notification or the menu.",
        ),
        Release(
            "1.11.0",
            19,
            "Compact graph controls",
            "Use the Y-axis menu for limits and scale options. Timeline zoom and Reset sit together.",
        ),
        Release(
            "1.10.0",
            18,
            "Adjustable Y-axis limits",
            "Set a separate minimum and maximum for each visible measurement or use − and + to zoom vertically. Limits stay fixed as you pan or zoom through time. Choose Auto all and Apply to restore automatic scaling.",
        ),
        Release(
            "1.9.2",
            17,
            "Totals from stored samples",
            "CSV and View graph use the saved Wh and Ah through the last sample. Reset and reversal corrections still apply. Raw JSON preserves the separate meter summary without a mismatch prompt.",
        ),
        Release(
            "1.9.1",
            16,
            "Energy and charge in both directions",
            "View graph and CSV add the magnitude of signed Wh and Ah changes, even through zero. Abrupt jumps are skipped. Jump to each change to compare with Raw graph. Raw JSON stays unchanged.",
        ),
        Release(
            "1.9.0",
            15,
            "Raw graphs and Wh recovery",
            "Raw graph reads the stored samples directly. Use View graph to preview the CSV. Both views let you jump to likely Wh resets. CSV adds the last saved Wh from each interrupted segment. Energy used during gaps is unknown.",
        ),
        Release(
            "1.8.1",
            14,
            "Visible time range",
            "Start, End and Width update as you zoom or pan. Graph times are rounded to whole seconds. CSV timestamps keep their original precision.",
        ),
        Release(
            "1.8.0",
            13,
            "Graph time and visible span",
            "Read elapsed time in hours, minutes and seconds. The timeline shows the total duration, then the visible span as you zoom or adjust the selected range.",
        ),
        Release(
            "1.7.1",
            12,
            "Simpler graph controls",
            "The graph shows time and sample position without the step buttons. Tap or drag to inspect a reading. Android and Mac now share the code for raw JSON exports and USB error handling.",
        ),
        Release(
            "1.7.0",
            11,
            "Meter totals and faster downloads",
            "CSV and graphs use the meter’s saved energy and capacity, with its summary on the last row. USB downloads use smaller blocks. If the last reading differs from the summary, you can review both before saving raw JSON.",
        ),
        Release(
            "1.6.0",
            10,
            "Positive readings",
            "CSV exports and graphs show the magnitude of each reading, including when you open older files. Timing and the calculation of energy and capacity are unchanged. Raw JSON keeps the original signs.",
        ),
        Release(
            "1.5.0",
            9,
            "Release history",
            "Open What’s New in About to see what changed in each Android version. The history is available offline, even without a meter.",
        ),
        Release(
            "1.4.1",
            8,
            "Easier-to-read storage sizes",
            "Browse storage now shows bytes, KB or MB for individual recordings and the combined total.",
        ),
        Release(
            "1.4.0",
            7,
            "More control over recordings",
            "Added About, storage totals, recording details and the meter serial number. Choose where to save an export or open another CSV from the graph. The app refreshes a changed recording list and asks before using a new reading count or interval.",
        ),
        Release(
            "1.3.0",
            6,
            "Graphs straight from the meter",
            "View a recording without saving a file, then save the CSV without downloading it again. Compare up to six traces, hold a tile to isolate it and drag across the timeline to zoom. Downloads show progress and can be canceled.",
        ),
        Release(
            "1.2.0",
            5,
            "See small changes",
            "The graph focuses on small variations even when a few readings fall far outside the usual range. Amber markers flag those readings. Full range brings them back into view.",
        ),
        Release(
            "1.1.1",
            4,
            "Automatic recording intervals",
            "Removed the custom interval option. CSV timestamps and running totals use the interval saved by the meter.",
        ),
        Release(
            "1.1.0",
            3,
            "Interactive CSV graphs",
            "Open a saved CSV or view a graph after export. Drag to inspect exact readings, pinch to zoom and use two fingers to pan.",
        ),
        Release(
            "1.0.1",
            2,
            "Corrected sample timing",
            "Fixed a mix-up between the sample limit and recording interval that could show 1-second readings as 10 seconds apart. Re-export affected recordings to correct their timestamps and totals.",
        ),
        Release(
            "1.0.0",
            1,
            "First Android release",
            "Connect a KM003C over USB-C, browse saved recordings and export compatible CSV or raw JSON. Save files in Downloads and share them with other apps.",
        ),
    )
