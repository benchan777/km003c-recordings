ObjC.import("Foundation");

const header = "Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)";
function quote(value) {
    return "'" + String(value).replace(/'/g, "'\\''") + "'";
}
function safeName(name) {
    return String(name).split(".")[0].replace(/[^A-Za-z0-9_-]/g, "").slice(0, 48) || "recording";
}
function plain(x) {
    if (!x) return "0";
    return x.toFixed(12).replace(/0+$/, "").replace(/\.$/, "");
}
function compact(x) {
    return plain(Number(x.toPrecision(6)));
}
function number(x, label) {
    if (typeof x !== "number" || !Number.isFinite(x)) throw Error("Invalid " + label + " in the recording.");
    return x;
}
function makeCsv(log) {
    const meta = log.metadata;
    const ms = number(meta.interval_ms, "sample interval");
    if (!Number.isInteger(ms) || ms <= 0) throw Error("The recording interval must be a positive whole number of milliseconds.");
    if (!Array.isArray(log.samples) || log.samples.length !== meta.sample_count || !log.samples.length)
        throw Error("The downloaded recording was empty or incomplete.");
    const csv = [header];
    let wh = 0, ah = 0;
    log.samples.forEach((r, i) => {
        if (r.index !== i) throw Error("The recording has a missing or out-of-order reading.");
        const v = number(r.voltage_uv, "voltage") / 1000000;
        const a = number(r.current_ua, "current") / 1000000;
        if (i) {
            wh += v * a * ms / 3600000;
            ah += a * ms / 3600000;
        }
        // The compatible format derives W and ohms from the displayed V and A.
        const vd = Number(v.toFixed(3)), ad = Number(a.toFixed(3));
        csv.push([plain(vd), plain(ad), compact(vd * ad), ad ? compact(vd / ad) : "0",
                  wh.toFixed(6), ah.toFixed(6), i * ms].join(","));
    });
    return csv.join("\r\n") + "\r\n";
}

function run(argv) {
    const ui = Application.currentApplication();
    ui.includeStandardAdditions = true;
    const title = "KM003C Offline Recordings";
    const cli = argv[0];
    const fm = $.NSFileManager.defaultManager;
    function ask(message, buttons, defaultButton) {
        return ui.displayDialog(message, {withTitle:title, buttons, defaultButton}).buttonReturned;
    }
    function shell(args) {
        return ui.doShellScript(args.map(quote).join(" "));
    }
    function devices() {
        const entries = JSON.parse(shell([cli, "devices"]).trim());
        if (!Array.isArray(entries) || !entries.every(d => typeof d.bus === "string" &&
            Number.isInteger(d.address) && (d.serial === null || typeof d.serial === "string")))
            throw Error("The USB helper returned an invalid device list.");
        return entries;
    }
    function route(device) {
        const args = [cli, "--usb-bus=" + device.bus, "--usb-address=" + device.address];
        if (device.serial) args.push("--usb-serial=" + device.serial);
        return args;
    }
    function catalog(device) {
        const reply = shell(route(device).concat(["metadata", "--json"])).trim().replace(/\r\n?/g, "\n");
        if (reply === "No offline logs are stored on the device.") return [];
        // Some releases print diagnostics above their JSON on stdout.
        const start = reply.indexOf("\n[") >= 0 ? reply.indexOf("\n[") + 1 : reply.indexOf("[");
        const entries = JSON.parse(reply.slice(start));
        if (!Array.isArray(entries)) throw Error("The meter did not return a recording list.");
        return entries;
    }
    function read(device, selected, index, format, dest) {
        function same(a,b) {
            return a && b && ["filename","sample_count","interval_ms"].every(k => a[k] === b[k]);
        }
        const temp = shell(["/usr/bin/mktemp", "-d", "/tmp/km003c-app.XXXXXXXX"]).trim();
        try {
            // The helper checks the catalog and downloads on one USB connection.
            // Only retry a transport timeout, and never reuse a partial file.
            let path = "";
            for (let attempt = 0; attempt < 2; attempt++) {
                path = temp + "/capture-" + attempt + ".json";
                try {
                    shell(route(device).concat(["download", "--index", index, "--format", "json", "--output", path,
                        "--expected-name=" + selected.filename, "--expected-samples=" + selected.sample_count,
                        "--expected-interval=" + selected.interval_ms]));
                    break;
                } catch (e) {
                    if (attempt || !/time\s*out|timed\s*out|elapsed\(/i.test(String(e.message || e))) throw e;
                    shell(["/bin/sleep", "1"]);
                }
            }
            const data = $.NSData.dataWithContentsOfFile(path);
            if (!data || !data.length || data.length > 16777216) throw Error("No usable recording was downloaded.");
            const original = ObjC.unwrap($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding));
            const parsed = JSON.parse(original);
            if (!same(parsed.metadata, selected) || !Array.isArray(parsed.samples) ||
                parsed.samples.length !== selected.sample_count || !parsed.samples.length)
                throw Error("The recording changed or the transfer was incomplete.");
            const out = format === "json" ? data : $(makeCsv(parsed)).dataUsingEncoding($.NSUTF8StringEncoding);
            if (!out.writeToFileOptionsError(dest, $.NSDataWritingWithoutOverwriting, null))
                throw Error("Could not save that file. Choose a writable location and a new filename.");
            return parsed.samples.length;
        } finally {
            fm.removeItemAtPathError(temp, null);
        }
    }
    try {
        if (!cli || !fm.isExecutableFileAtPath(cli)) throw Error("The app’s bundled USB helper is missing. Unzip a fresh copy.");
        let selectedKey = null;
        const key = d => d.serial ? "serial:" + d.serial + ":" + d.bus + ":" + d.address : d.bus + ":" + d.address;
        const refresh = "Refresh device list";
        while (true) {
            // Only enumerate USB descriptors during launch and refresh.
            // The chosen device is opened only when List Recordings is pressed.
            const connected = devices();
            if (!connected.length) {
                if (ask("No POWER-Z KM003C detected. Connect the meter’s HID port with a USB data cable, then refresh.",
                        ["Quit", "Refresh"], "Refresh") !== "Refresh") return;
                continue;
            }
            const labels = connected.map((device, i) => (i + 1) + ". POWER-Z KM003C" +
                (device.serial ? "  ·  Serial " + device.serial : "  ·  USB address " + device.address));
            const preferred = connected.findIndex(d => key(d) === selectedKey);
            const picked = ui.chooseFromList(labels.concat([refresh]), {
                withTitle: title, withPrompt: "Choose a detected Power-Z meter.",
                defaultItems: [labels[preferred >= 0 ? preferred : 0]], okButtonName: "List Recordings",
                cancelButtonName: "Quit"
            });
            if (!picked || !picked.length) return;
            if (picked[0] === refresh) continue;
            const deviceIndex = labels.indexOf(picked[0]);
            const device = connected[deviceIndex];
            if (!device) throw Error("The selected meter was not recognized.");
            selectedKey = key(device);
            // Keep the current catalog until the user switches devices or returns.
            try {
                const entries = catalog(device);
                if (!entries.length) {
                    ask("This meter has no saved recordings. Check Storage > Data on the meter.", ["OK"], "OK");
                    continue;
                }
                const recordings = entries.map((item, i) =>
                    (i+1)+". "+item.filename+"  ·  "+item.sample_count+" samples  ·  "+item.interval_ms+" ms");
                const meterLabel = "POWER-Z KM003C" + (device.serial ? " · Serial " + device.serial : "");
                while (true) {
                    const choice = ui.chooseFromList(recordings, {withTitle: title,
                        withPrompt: meterLabel + " — choose a saved recording.",
                        defaultItems: [recordings[0]], okButtonName: "Continue", cancelButtonName: "Devices"});
                    if (!choice || !choice.length) break;
                    const index = recordings.indexOf(choice[0]), item = entries[index];
                    if (!item) throw Error("The recording selection was not recognized.");
                    const action = ask("Choose an export format for "+item.filename+".",
                                       ["Back","Raw JSON","Compatible CSV"], "Compatible CSV");
                    if (action === "Back") continue;
                    const format = action === "Raw JSON" ? "json" : "csv";
                    const name = safeName(item.filename) + (format === "json" ? "-raw.json" : "-converted.csv");
                    let destination;
                    try { destination = ui.chooseFileName({withPrompt:"Save the downloaded recording", defaultName:name}).toString(); }
                    catch (error) { if (error.errorNumber === -128) continue; throw error; }
                    const count = read(device, item, index, format, destination);
                    ask("Saved "+count+" readings to "+destination+".", ["OK"], "OK");
                }
            } catch (error) {
                if (error.errorNumber !== -128)
                    ask(String(error.message || error) + "\n\nIf this happens again, finish any active recording, close other meter apps, and reconnect the USB data cable before trying again.", ["OK"], "OK");
            }
        }
    } catch (error) {
        if (error.errorNumber !== -128)
            ask(String(error.message || error) + "\n\nIf the meter isn't detected, close other meter apps and reconnect with a known USB data cable.", ["OK"], "OK");
    }
}
