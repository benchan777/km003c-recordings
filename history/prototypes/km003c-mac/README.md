# KM003C Offline Recordings for Mac

This package builds a Finder app with native macOS dialogs. It has no browser,
web server, third-party Python packages, or cloud service. It reads saved
recordings; it does not change settings, start or stop recording, or erase
storage.

## One-time setup

1. Unzip this folder on your Mac. Open Terminal in the extracted folder.
2. Confirm `python3 --version` works. If needed, install Python 3.9+ (a
   Homebrew or python.org install also works). If macOS prompts for the
   Command Line Tools, follow that prompt.
3. If you already set up the USB helper for the browser version, skip this
   step. Otherwise, install a current Rust toolchain from https://rustup.rs/
   and run:

       bash "Install USB Helper.command"

   This installs only the public `offline-log` command from km003c-rs v0.4.0;
   there is no firmware update or driver change. If the Rust build asks for
   Apple's command-line tools, run `xcode-select --install` and retry.
4. Build the Mac app:

       bash "Build Mac App.command"

   This uses the Mac's built-in Script Editor compiler and creates the locally
   signed **KM003C Offline Recordings.app** beside these files. Double-click it
   in Finder whenever you want to export a recording. The source/build files
   are provided instead of a precompiled, notarized binary.

## Use

Connect the Mac to the separate HID/PC USB-C port with a USB **data** cable.
Close PowerScope or POWER-Z Lab, finish any active recording on the meter,
and connect just one KM003C. In the app, choose **List Recordings**, select a
saved recording, choose **Compatible CSV** or **Raw JSON**, then pick a filename.

CSV uses your seven-column format, with a suggested filename like
`A02-converted.csv`. Wh and Ah start at zero and use the current row over the
preceding interval, with no averaging. Raw JSON retains the original onboard
readings and counters. Existing exports are not overwritten.

If no entries appear, check Storage > Data on the meter. If the meter powers on
but the app cannot find it, try a known data cable directly in a Mac USB port.
The app displays the helper's error if the helper cannot read the meter.

USB helper: https://github.com/okhsunrog/km003c-rs
