# KM003C Recordings

**Read, graph and export saved POWER-Z KM003C recordings directly on your Mac or Android phone.**

Record a charging session on the meter, then plug it into your phone or Mac. Explore the graph before saving a file. No Windows PC, account or internet connection required.

[Download for Mac](https://github.com/benchan777/km003c-recordings/releases/download/mac-v2.2.0/KM003C-Offline-Recordings-Mac-v2.2.0.zip) · [Download for Android](https://github.com/benchan777/km003c-recordings/releases/download/android-v2.3.0/KM003C-Android-2.3.0.apk) · [All releases](https://github.com/benchan777/km003c-recordings/releases)

## Why use KM003C Recordings?

POWER-Z’s [KM003C desktop software](https://www.power-z.com/blogs/technical-support/power-z-km003c-km002c-technical-support) supports Windows. Its [user manual](https://docs.google.com/document/d/1T55UeixUNN9La3tzAF0jO45Snw_rrd9RVGt3XQeRIM8) lists macOS support as in development. The [official Android app](https://play.google.com/store/apps/details?id=cn.powerz.powerdumper) reports the phone’s own charging and battery activity.

These native apps read sessions stored **on the meter**. You can use your phone to review a laptop charging test or a power bank discharge, even if the phone played no part in the test.

## Screenshots

Mac is on the left and Android on the right. Both apps show the same simulated charging session. Select any screenshot to enlarge it.

### Saved recordings

<p align="center">
  <a href="docs/screenshots/mac-recordings.png"><img src="docs/screenshots/mac-recordings.png" width="71%" alt="Mac recordings table with A07.d selected, showing reading counts, intervals and durations"></a>
  <a href="docs/screenshots/android-recordings.png"><img src="docs/screenshots/android-recordings.png" width="25%" alt="Android recordings list with seven saved sessions and their storage usage"></a>
</p>

### Graph viewer

<p align="center">
  <a href="docs/screenshots/mac-graph.png"><img src="docs/screenshots/mac-graph.png" width="73%" alt="Mac graph of A07.d showing charging power falling as accumulated energy rises"></a>
  <a href="docs/screenshots/android-graph.png"><img src="docs/screenshots/android-graph.png" width="22%" alt="Android graph of A07.d with power and energy readings at the selected sample"></a>
</p>

## What you can do with a saved recording

| When you want to… | Try this |
| --- | --- |
| Find out why charging slowed down | Show power, voltage and current together. Hover on Mac or drag on Android to read all three at the same instant. |
| Check a brief dip in a long session | Drag across the overview below the graph. It keeps the full session and its peaks visible while you zoom in. |
| See small voltage changes | Choose **Y-axis → Precision**. Switch back to **Auto** for a steadier view, or set exact limits to compare tests on the same scale. |
| See the overall trend | Turn on **Smooth Lines**. It averages up to five neighboring samples for voltage, current, power and resistance. The readouts, energy, capacity and exports stay unchanged. |
| Revisit a test away from the meter | Open a previously exported CSV on either platform. On Android, you can also share an export directly from the app. |

## When the energy counter drops to zero

Imagine a power interruption resets the meter after 12 Wh. It records another 3 Wh before the test ends. How can you tell whether your CSV includes both parts?

ChargerLAB’s [Windows recording guide](https://www.chargerlab.com/how-to-use-chargerlab-power-z-km003c-tester-to-record-charging-data-offline/) covers graphing and CSV export. KM003C Recordings adds three ways to check your results that the guide doesn’t describe.

1. **Compare Raw and Processed at the same instant.** Switch views without downloading the recording again or losing your zoom. Raw shows the counter drop. If the apps detect a clear restart, Processed shows the combined **15 Wh** you’ll see in the CSV.
2. **Jump to a suspicious change.** Review likely resets and reversals in energy (Wh) and capacity (Ah). An **Uncertain Wh/Ah** marker flags changes worth checking before you rely on the total.
3. **Keep the original signed readings.** Export raw JSON to preserve the meter’s signed samples and separate recording summary alongside your processed CSV.

Both graphs and the CSV show positive magnitudes. Processed totals count changes in either direction using the counters saved with each sample. The meter’s summary never replaces the last sample. If a jump has no reliable starting point, the apps add nothing for that interval. Energy transferred while the meter was off cannot be recovered.

## Get started

| Platform | Requirements | Installation |
| --- | --- | --- |
| Mac | Apple Silicon, macOS 12 or later | Unzip the download and move the app to Applications. The app is ad hoc signed and has no Apple notarization. See [Apple’s first-open guidance](https://support.apple.com/en-us/102445). |
| Android | Android 11 or later, ARM64 and USB host support | Open the APK and follow the installation prompts. Allow USB access when you connect the meter. |

1. Finish the recording on the KM003C.
2. Connect a USB data cable to the meter’s separate **HID/PC** port. The main USB-C connectors carry the power being measured.
3. Select a recording and choose **View Graph** for the CSV preview or open the raw graph to inspect stored samples. Once the graph loads, you can unplug the meter.
4. Choose **Save CSV** from either view for the processed data. To preserve the original signs and summary, export **Raw JSON** from the recordings list.

## Privacy and meter access

The apps read saved recordings without changing meter settings or erasing sessions. Opening a graph keeps the download in memory until you leave the viewer. You decide which files to save or share.

For live capture, protocol analysis and firmware updates, use POWER-Z’s Windows software.

---

KM003C Recordings is an independent project unaffiliated with POWER-Z or ChargerLAB. USB support is based on [km003c-rs](https://github.com/okhsunrog/km003c-rs/tree/v0.4.0) ([MIT](https://github.com/benchan777/km003c-recordings/blob/main/km003c-rust/LICENSE-MIT) / [Apache 2.0](https://github.com/benchan777/km003c-recordings/blob/main/km003c-rust/LICENSE-APACHE)).
