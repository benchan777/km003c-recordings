#!/usr/bin/env python3
"""Read saved KM003C recordings and export them for the native Mac app."""
import argparse
import csv
from decimal import Decimal as D
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HEADER = ("Voltage(V)", "Current(A)", "Power(W)", "Resistance(R)",
          "Energy(Wh)", "Capacity(Ah)", "Time(ms)")
MICRO = D(1000000)


def plain(x):
    if not x:
        return "0"
    s = format(x, "f")
    return s.rstrip("0").rstrip(".") if "." in s else s


def compatible_csv(log):
    metadata = log["metadata"]
    interval = D(str(metadata["interval_ms"]))
    samples = log["samples"]
    if not samples or len(samples) != int(metadata["sample_count"]):
        raise ValueError("The download was empty or incomplete. Refresh the list and try again.")
    if not interval.is_finite() or interval <= 0 or interval != interval.to_integral_value():
        raise ValueError("This measurement interval cannot be represented as whole milliseconds.")
    stream = io.StringIO(newline="")
    writer = csv.writer(stream, lineterminator="\r\n")
    writer.writerow(HEADER)
    wh = ah = D(0)
    for ix, row in enumerate(samples):
        if row["index"] != ix:
            raise ValueError("A measurement is missing or out of sequence.")
        v = D(str(row["voltage_uv"])) / MICRO
        a = D(str(row["current_ua"])) / MICRO
        if not (v.is_finite() and a.is_finite()):
            raise ValueError("The meter returned an invalid reading.")
        if ix:
            # Current row represents the preceding interval; no averaging.
            wh += v * a * interval / 3600000
            ah += a * interval / 3600000
        v, a = (x.quantize(D(".001")) for x in (v, a))
        w = D(format(v * a, ".6g"))
        ohm = D(format(v / a, ".6g")) if a else D(0)
        writer.writerow((plain(v), plain(a), plain(w), plain(ohm),
                         f"{wh:.6f}" if wh else "0.000000",
                         f"{ah:.6f}" if ah else "0.000000", ix * int(interval)))
    return stream.getvalue().encode("ascii")


class Bridge:
    def __init__(self, executable=None, legacy=False):
        if executable:
            self.executable = str(Path(executable).expanduser().resolve())
            self.legacy = legacy
        else:
            self.executable = shutil.which("km003c") or shutil.which("offline-log")
            self.legacy = bool(self.executable and Path(self.executable).name == "offline-log")
        self.command = None

    def run(self, *args):
        if not self.executable:
            raise ValueError("KM003C helper not found. Run Install USB Helper.command from the setup folder, then reopen the app.")
        try:
            return subprocess.run([self.executable, *args], capture_output=True, text=True,
                                  timeout=90, check=True).stdout.strip()
        except subprocess.TimeoutExpired as exc:
            raise ValueError("The meter did not respond. Close PowerScope or POWER-Z Lab, reconnect the USB data cable, and try again.") from exc
        except subprocess.CalledProcessError as exc:
            message = (exc.stderr.strip() or exc.stdout.strip() or "No details from the USB helper.")[-1800:]
            raise ValueError(message) from exc

    def catalog(self):
        if self.command is None and not self.legacy:
            help_text = self.run("--help")
            for candidate in ("recordings", "logs"):
                if re.search(r"^\s*" + candidate + r"\s", help_text, re.M):
                    self.command = candidate
                    break
            if self.command is None:
                raise ValueError("This helper does not advertise the stored-recordings command. See README.md.")
        command = ["metadata"] if self.legacy else [self.command, "list"]
        result = self.run(*command, "--json")
        entries = [] if result == "No offline logs are stored on the device." else json.loads(result)
        if not isinstance(entries, list):
            raise ValueError("The USB helper returned an unexpected catalog format.")
        return entries

    def download(self, index, expected):
        with tempfile.TemporaryDirectory(prefix="km003c-recording-") as temp:
            path = Path(temp) / "recording.json"
            prefix = [] if self.legacy else [self.command]
            self.run(*prefix, "download", "--index", str(index),
                     "--format", "json", "--output", str(path))
            if not path.is_file():
                raise ValueError("No recording was downloaded. Refresh the list and try again.")
            if path.stat().st_size > 16 * 1024 * 1024:
                raise ValueError("The downloaded recording exceeds the 16 MB safety limit.")
            raw = path.read_bytes()
        log = json.loads(raw)
        if any(expected.get(key) != log["metadata"].get(key)
               for key in ("filename", "sample_count", "interval_ms")):
            raise ValueError("The recording changed. Refresh the list before downloading again.")
        return log, raw



def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", default=os.environ.get("KM003C_CLI"))
    sub = parser.add_subparsers(dest="operation", required=True)
    sub.add_parser("list")
    export = sub.add_parser("export")
    export.add_argument("index", type=int)
    export.add_argument("filename")
    export.add_argument("samples", type=int)
    export.add_argument("interval")
    export.add_argument("format", choices=("csv", "json"))
    export.add_argument("output", type=Path)
    args = parser.parse_args()
    cli = args.cli
    if not cli:
        cli = next((str(p) for p in (
            Path.home()/".cargo/bin/km003c", Path.home()/".cargo/bin/offline-log",
            Path("/opt/homebrew/bin/km003c"), Path("/usr/local/bin/km003c"),
            Path("/opt/homebrew/bin/offline-log"), Path("/usr/local/bin/offline-log"),
        ) if p.is_file() and os.access(p, os.X_OK)), None)
    try:
        bridge = Bridge(cli, bool(cli and Path(cli).name == "offline-log"))
        entries = bridge.catalog()
        if args.operation == "list":
            print(json.dumps([
                {"filename":row["filename"],"sample_count":row["sample_count"],
                 "interval_ms":row["interval_ms"]} for row in entries
            ]))
            return
        if not 0 <= args.index < len(entries):
            raise ValueError("The recording list changed. List the recordings again.")
        expected = entries[args.index]
        if (expected["filename"] != args.filename
                or expected["sample_count"] != args.samples
                or D(str(expected["interval_ms"])) != D(args.interval)):
            raise ValueError("The recording list changed. List the recordings again.")
        log, raw = bridge.download(args.index, expected)
        data = raw if args.format == "json" else compatible_csv(log)
        # The Save dialog handles overwrite confirmation, but keep this second
        # guard so no version of the app can replace an existing file silently.
        with args.output.open("xb") as target:
            target.write(data)
        print(f"Saved {len(log['samples']):,} readings to {args.output}")
    except (ValueError, OSError, KeyError, TypeError, ArithmeticError) as exc:
        parser.exit(1, f"{exc}\n")


if __name__ == "__main__":
    main()
