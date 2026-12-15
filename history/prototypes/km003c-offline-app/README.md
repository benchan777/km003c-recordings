# KM003C Offline Recordings

A local browser app for saved measurements on the POWER-Z KM003C. It does not
start or stop logging, delete recordings, change settings, or upload anything.
The USB helper runs on the Mac the meter is connected to. The app opens only on
127.0.0.1 and stops when you press Ctrl+C in Terminal.

## Setup on a Mac

1. Download and unzip this folder. Open Terminal in the extracted folder.
2. If you already have the km003c CLI, skip the install below. The app can use its
   recordings/logs commands, or the older offline-log utility.
3. Otherwise, install Rust using https://rustup.rs/ if cargo is not available.
   Then install the pinned offline-log helper once:

   ```sh
   cargo install --locked --git https://github.com/okhsunrog/km003c-rs.git --tag v0.4.0 --bin offline-log km003c-cli
   ```

   If macOS says the compiler tools are missing, run `xcode-select --install`
   and retry when the install finishes. If cargo reports an old toolchain, run
   `rustup update stable`.

4. Plug a data-capable cable from the Mac into the meter's separate HID/PC USB-C
   port. Finish any active recording on the meter and close PowerScope,
   POWER-Z Lab, and other meter apps. Keep only one meter plugged in.
5. Run:

   ```sh
   python3 km003c_offline.py
   ```

   If the browser does not open, copy the local URL printed in Terminal.
   Click **List recordings**, then **Download CSV** beside the recording.
   The browser saves it as, for example, `A02-converted.csv`. **Raw JSON**
   preserves the exact integer readings and original device counters.

If the helper is installed but not on PATH, launch with:
`python3 km003c_offline.py --cli "$HOME/.cargo/bin/offline-log"`.
If nothing appears, check that the recording is visible on the meter under
Storage > Data and try a known USB data cable. The meter can light up from a
charge-only cable without exchanging data. The app surfaces errors from the helper
rather than treating them as "no recordings." It does not ask you to update
firmware or change USB drivers.

## CSV format

The seven-column format is Voltage(V), Current(A), Power(W), Resistance(R),
Energy(Wh), Capacity(Ah), Time(ms), with CRLF line endings. Voltage and current
use up to three decimal places, matching the sample. Wh and Ah start at zero
and are recomputed to six decimal places using each current row's full-precision
measurements and the saved interval, with no averaging. Time is relative to the
first sample, not a wall clock. Signed current is preserved. Resistance is
derived from voltage/current; zero is used when the displayed current is zero.
The meter's raw counters are not used for the compatible CSV.

## References and verification

USB helper source and documentation: https://github.com/okhsunrog/km003c-rs
PowerScope reference: https://blog.oxplot.com/powerscope/

The live hardware connection must be tested on the Mac with a physical meter.
The included app uses Python's standard library; the USB helper is separate.
