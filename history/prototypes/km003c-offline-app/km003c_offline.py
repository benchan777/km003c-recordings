#!/usr/bin/env python3
"""Local, read-only browser UI for POWER-Z KM003C onboard recordings."""
import argparse
import csv
from decimal import Decimal as D
from html import escape
from http.server import BaseHTTPRequestHandler, HTTPServer
import io
import json
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
from urllib.parse import parse_qs
import webbrowser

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
            raise ValueError("KM003C helper not found. See the setup instructions in README.md.")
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


CSS = """
:root{color-scheme:dark;background:#10161c;color:#e7eef3;font:16px/1.55 system-ui,sans-serif}
*{box-sizing:border-box}main{max-width:940px;margin:clamp(24px,7vw,85px) auto;padding:0 20px}
header{border-bottom:1px solid #33424e;padding-bottom:23px;margin-bottom:24px}
.eyebrow{font-size:.88rem;color:#83e2ca;letter-spacing:.07em}h1{font-size:clamp(2rem,6vw,3.6rem);line-height:1.08;margin:.4em 0}
h2{margin:.1em 0 .4em;font-size:1.5rem}p{margin:.4em 0 1em;color:#b8c8d4}a{color:#83e2ca}
section{padding:clamp(16px,3vw,28px);border:1px solid #33424e;border-radius:15px;background:#18222c;margin-bottom:18px}
form{margin:0}button{font:inherit;cursor:pointer;font-weight:650;border:0;border-radius:8px;background:#83e2ca;color:#10161c;padding:.55rem .85rem}
button.secondary{background:#294356;color:#f2f6fa}button:focus-visible,a:focus-visible{outline:3px solid white;outline-offset:3px}
.cards{display:grid;gap:10px;margin:16px 0 0}.record{border-top:1px solid #33424e;padding:14px 0 3px;display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap}
.record p{margin:0}.actions{display:flex;gap:8px;flex-wrap:wrap}.error{border-color:#e19a90}pre{white-space:pre-wrap;overflow-wrap:anywhere}
.muted{color:#b8c8d4;font-size:.92rem}.count{font-variant-numeric:tabular-nums}
"""


def page(body, token):
    return ("""<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>KM003C offline recordings</title><style>""" + CSS + """</style><main>
<header><div class="eyebrow">POWER-Z KM003C · LOCAL USB</div>
<h1>Offline recordings</h1>
<p>Read measurements already saved on your meter. No live recording, uploads, or device changes.</p></header>"""
            + body + """<p class="muted">Connect the meter’s HID port to this Mac with a USB data cable.
Close other meter apps and finish any active recording on the meter before exporting.</p>
</main></html>""").encode()


def form(token, route, name, *, index=None, generation=None, kind=None, secondary=False):
    fields = {"token": token}
    if index is not None:
        fields.update(index=index, generation=generation, kind=kind)
    inputs = "".join(f'<input type="hidden" name="{k}" value="{escape(str(v), quote=True)}">'
                     for k, v in fields.items())
    cls = ' class="secondary"' if secondary else ""
    return (f'<form action="{route}" method="post">{inputs}'
            f'<button type="submit"{cls}>{escape(name)}</button></form>')


class Server(HTTPServer):
    def __init__(self, port, bridge):
        super().__init__(("127.0.0.1", port), Handler)
        self.origin = f"http://127.0.0.1:{self.server_port}"
        self.token = secrets.token_hex(24)
        self.bridge = bridge
        self.entries = []
        self.generation = ""
        self.scanned = False


class Handler(BaseHTTPRequestHandler):
    def setup(self):
        super().setup()
        self.connection.settimeout(8)

    def log_message(self, *args):
        pass

    def response(self, data, mime, status=200, name=None):
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Security-Policy",
                         "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'")
        if name:
            self.send_header("Content-Disposition", f'attachment; filename="{name}"')
        self.end_headers()
        self.wfile.write(data)

    def has_local_host(self):
        return self.headers.get("Host") == f"127.0.0.1:{self.server.server_port}"

    def view(self, error=None):
        srv = self.server
        html = ""
        if error:
            html += f'<section class="error" role="alert"><h2>Couldn’t read recordings</h2><pre>{escape(str(error))}</pre></section>'
        html += '<section><h2>Recordings on the meter</h2>'
        html += form(srv.token, "/scan", "Refresh recordings" if srv.scanned else "List recordings")
        if srv.scanned and not srv.entries:
            html += "<p>No saved recordings found.</p>"
        if srv.entries:
            html += '<div class="cards">'
            for ix, record in enumerate(srv.entries):
                name = escape(str(record.get("filename", f"Recording {ix + 1}")))
                count = escape(str(record.get("sample_count", "?")))
                interval = escape(str(record.get("interval_ms", "?")))
                html += f'<div class="record"><div><strong>{name}</strong><p class="count">{count} samples · {interval} ms apart</p></div><div class="actions">'
                for kind, label in (("csv", "Download CSV"), ("json", "Raw JSON")):
                    html += form(srv.token, "/download", label, index=ix, kind=kind,
                                 generation=srv.generation, secondary=kind=="json")
                html += "</div></div>"
            html += "</div>"
        html += "</section><section><h2>Export format</h2><p>CSV matches the seven-column meter format. Watt-hours and amp-hours are recalculated using each current reading, without averaging. Raw JSON retains the original measurements and counters.</p></section>"
        return self.response(page(html, srv.token), "text/html; charset=utf-8", 400 if error else 200)

    def do_GET(self):
        if not self.has_local_host() or self.path != "/":
            return self.response(b"Not found", "text/plain", 404)
        self.view()

    def do_POST(self):
        srv = self.server
        if not self.has_local_host() or self.headers.get("Origin") != srv.origin:
            return self.response(b"Only the local app can send commands.", "text/plain", 403)
        if self.path not in ("/scan", "/download"):
            return self.response(b"Not found", "text/plain", 404)
        try:
            length = int(self.headers.get("Content-Length", "0"))
            if not 1 <= length <= 2048 or self.headers.get_content_type() != "application/x-www-form-urlencoded":
                raise ValueError("Invalid app request.")
            data = parse_qs(self.rfile.read(length).decode(), strict_parsing=True, max_num_fields=4)
            if any(len(v) != 1 for v in data.values()):
                raise ValueError("Invalid app request.")
            values = {k: v[0] for k, v in data.items()}
            if not secrets.compare_digest(values.get("token", "").encode(), srv.token.encode()):
                return self.response(b"Refresh the local app.", "text/plain", 403)
            if self.path == "/scan":
                srv.entries = []
                srv.scanned = False
                srv.entries = srv.bridge.catalog()
                srv.generation = secrets.token_hex(12)
                srv.scanned = True
                return self.view()
            index = int(values["index"])
            kind = values["kind"]
            if (values["generation"] != srv.generation or not 0 <= index < len(srv.entries)
                    or kind not in ("csv", "json")):
                raise ValueError("Refresh the list and select a recording again.")
            log, raw = srv.bridge.download(index, srv.entries[index])
            stem = str(log["metadata"].get("filename", "")).split(".")[0]
            stem = re.sub(r"[^A-Za-z0-9_-]", "", stem)[:48] or f"recording-{index}"
            if kind == "json":
                return self.response(raw, "application/json", name=f"{stem}-raw.json")
            return self.response(compatible_csv(log), "text/csv", name=f"{stem}-converted.csv")
        except (ValueError, OSError, KeyError, TypeError, ArithmeticError) as exc:
            return self.view(exc)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", help="path to km003c or offline-log")
    parser.add_argument("--legacy", action="store_true", help="use offline-log syntax with --cli")
    parser.add_argument("--port", type=int, default=0, help="local app port; default picks an available port")
    parser.add_argument("--no-browser", action="store_true", help="print URL without opening it")
    args = parser.parse_args()
    bridge = Bridge(args.cli, args.legacy or bool(args.cli and Path(args.cli).name == "offline-log"))
    try:
        with Server(args.port, bridge) as app:
            url = app.origin + "/"
            print(f"KM003C Offline Recordings: {url} (Ctrl+C to stop)", flush=True)
            if not args.no_browser:
                webbrowser.open(url)
            app.serve_forever()
    except KeyboardInterrupt:
        pass
    except OSError as exc:
        parser.exit(1, f"Could not start the local app: {exc}\n")


if __name__ == "__main__":
    main()
