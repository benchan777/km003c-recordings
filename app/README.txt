KM003C Offline Recordings for Mac

1. Unzip the download and open KM003C Offline Recordings.app in Finder.
2. Use a USB data cable from the Mac to the meter's separate HID/PC port.
   Finish the active session on the meter and quit PowerScope or other meter apps.
3. Choose List Recordings, select a saved recording, and choose Compatible CSV
   or Raw JSON. Pick where to save the file.

USB support is bundled. There is no browser, Python, Rust, driver, or separate
helper installation. The app only lists and reads stored measurements. It
does not write settings, erase recordings, flash firmware, or send your data
to a server. The raw JSON preserves device counters. The compatible CSV uses
the latest reading per interval for Wh and Ah, with no averaging.

This Universal build contains Apple Silicon and Intel executables. It was
cross-built and is not Apple-notarized. Apple explains first-launch checks at:
https://support.apple.com/en-us/102445
Never disable Gatekeeper or other Mac security features.

USB support: offline-log from km003c-rs v0.4.0
https://github.com/okhsunrog/km003c-rs/tree/v0.4.0
The two upstream license texts are included in the app's Resources.
