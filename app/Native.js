ObjC.import("Foundation");
try { ObjC.import("AppKit"); } catch (_) {}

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
// The original firmware counters provide an independent cadence check. Only
// use stable, moving readings and require charge and energy to agree.
function intervalEvidence(log) {
    const candidates = [];
    const rows = log.samples;
    for (let i = 1; i < rows.length; i++) {
        const p = rows[i-1], c = rows[i];
        const a = c.current_ua, v = c.voltage_uv;
        if (![a,v,p.current_ua,p.voltage_uv,p.charge_uah,c.charge_uah,p.energy_uwh,c.energy_uwh].every(Number.isFinite) ||
            Math.abs(a) < 100000 || v < 1000000 ||
            Math.abs(a-p.current_ua) > Math.abs(a)*0.08 ||
            Math.abs(v-p.voltage_uv) > v*0.08) continue;
        const ca = (c.charge_uah-p.charge_uah) * 3600000/a;
        const ew = (c.energy_uwh-p.energy_uwh) * 3600000/(v*a/1000000);
        if (ca < 700 || ca > 145000 || ew < 700 || ew > 145000 ||
            Math.abs(ca-ew) > 0.18*Math.max(ca,ew)) continue;
        candidates.push(ca);
    }
    if (candidates.length < 16) return null;
    candidates.sort((a,b) => a-b);
    const median = candidates[Math.floor(candidates.length/2)];
    const ms = Math.round(median/1000)*1000;
    if (ms < 1000 || ms > 120000 || Math.abs(ms-median) > ms*0.18) return null;
    const confirming = candidates.filter(x => Math.abs(x-ms) <= ms*0.20).length;
    return confirming >= Math.max(16,Math.ceil(candidates.length*0.75)) ? {ms, confirming} : null;
}
function makeCsv(log, selectedInterval, update) {
    const meta = log.metadata;
    const ms = number(selectedInterval == null ? meta.interval_ms : selectedInterval, "sample interval");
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
        if (update && ((i + 1) % 256 === 0 || i + 1 === log.samples.length)) update(i + 1, log.samples.length);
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
    function customInterval(defaultMs) {
        const choice = ui.displayDialog("Enter the interval between samples in seconds. For example, type 1 for one reading per second.",
            {withTitle:title, defaultAnswer:String(defaultMs/1000), buttons:["Cancel","Use Interval"],
             defaultButton:"Use Interval", cancelButton:"Cancel"});
        const text = String(choice.textReturned).trim();
        if (!/^\d+(?:\.\d{1,3})?$/.test(text)) throw Error("Enter a sample interval in seconds, for example 1 or 2.5.");
        const ms = Math.round(Number(text)*1000);
        if (!Number.isFinite(ms) || ms < 1 || ms > 120000) throw Error("The interval must be between 0.001 and 120 seconds.");
        return ms;
    }
    function chooseInterval(log, override) {
        const recorded = number(log.metadata.interval_ms,"sample interval");
        if (override !== null) return override;
        const evidence = intervalEvidence(log);
        if (!evidence || Math.abs(evidence.ms-recorded) <= 0.20*Math.max(evidence.ms,recorded)) return recorded;
        const suggested = "Use " + evidence.ms/1000 + " s";
        const result = ask("The meter reports " + recorded/1000 + " s per reading, but its stored charge and energy suggest " +
            evidence.ms/1000 + " s. Choose the interval used when you recorded this session.",
            ["Cancel","Use Meter Interval",suggested],suggested);
        if (result === "Cancel") return null;
        return result === suggested ? evidence.ms : recorded;
    }
    function storage(entries, meter) {
        const labels = entries.map((e,i) => (i+1)+". "+e.filename+"  ·  "+e.sample_count+" readings");
        if (!labels.length) {
            ask(meter+" / Recordings\n\nNo saved recordings in the meter’s catalog.",["OK"],"OK");
            return;
        }
        while (true) {
            const picked=ui.chooseFromList(labels, {withTitle:"Meter Storage",withPrompt:
                meter+" / Recordings\n"+entries.length+" saved entries. The USB interface exposes this catalog, not a browseable disk.",
                defaultItems:[labels[0]],okButtonName:"Details",cancelButtonName:"Back"});
            if (!picked || !picked.length) return;
            const item=entries[labels.indexOf(picked[0])];
            if (!item) return;
            ask("Recordings / "+item.filename+"\n\nReadings: "+item.sample_count+
                "\nReported interval: "+item.interval_ms/1000+" s\nReported duration: "+
                (Number.isFinite(item.recorded_duration_seconds)?item.recorded_duration_seconds+" s":"not available")+
                "\nSample data: "+item.sample_count*16+" bytes",["OK"],"OK");
        }
    }
    function progressWindow() {
        try {
            const panel = $.NSPanel.alloc.initWithContentRectStyleMaskBackingDefer(
                $.NSMakeRect(0,0,410,104), $.NSWindowStyleMaskTitled, $.NSBackingStoreBuffered, false);
            panel.title = "Exporting Power-Z recording";
            panel.releasedWhenClosed = false;
            const label = $.NSTextField.alloc.initWithFrame($.NSMakeRect(21,61,368,22));
            label.bezeled = false; label.drawsBackground = false; label.editable = false;
            const bar = $.NSProgressIndicator.alloc.initWithFrame($.NSMakeRect(21,32,368,17));
            bar.minValue=0; bar.maxValue=100; bar.style=$.NSProgressIndicatorStyleBar;
            bar.usesThreadedAnimation=true;
            panel.contentView.addSubview(label);
            panel.contentView.addSubview(bar);
            panel.center;
            try {$.NSApplication.sharedApplication.setActivationPolicy($.NSApplicationActivationPolicyAccessory); $.NSApplication.sharedApplication.activateIgnoringOtherApps(true);} catch (_) {}
            function pump() { $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.04)); }
            return {
                visible:true,
                show(text,percent) {
                    if (!this.visible) return;
                    try {
                        label.stringValue=text;
                        if (percent == null) {
                            bar.indeterminate=true;
                            bar.startAnimation(bar);
                        } else {
                            bar.stopAnimation(bar);
                            bar.indeterminate=false;
                            bar.doubleValue=percent;
                        }
                        panel.makeKeyAndOrderFront(panel);
                        pump();
                    } catch (_) {this.visible=false;}
                },
                pump() {
                    try {pump();}
                    catch (_) {$.NSThread.sleepForTimeInterval(0.04);}
                },
                hide() {
                    try {bar.stopAnimation(bar);panel.orderOut(panel);} catch (_) {}
                },
                close() {
                    try {bar.stopAnimation(bar);panel.close;} catch (_) {}
                }
            };
        } catch (_) {
            // If AppKit cannot open a progress panel, leave export available.
            return {visible:false,show(){},pump(){},hide(){},close(){}};
        }
    }
    function downloadWithProgress(args, temp, attempt, progress) {
        if (!progress.visible) return shell(args);
        const errorPath=temp+"/usb-"+attempt+".txt";
        let task, out, err;
        function close(handle) {try {if (handle) handle.closeFile;} catch (_) {}}
        try {
            // JXA bridges JavaScript null as NSNull for Objective-C objects.
            // Create the empty stderr file without crossing that boundary.
            shell(["/usr/bin/touch",errorPath]);
            out=$.NSFileHandle.fileHandleForWritingAtPath("/dev/null");
            err=$.NSFileHandle.fileHandleForWritingAtPath(errorPath);
            if (!out || !err) throw Error("The progress window could not prepare its output.");
            task=$.NSTask.alloc.init;
            task.launchPath=args[0];
            task.arguments=$(args.slice(1).map(String));
            task.standardOutput=out;
            task.standardError=err;
        } catch (_) {
            // Nothing has launched yet. Keep the known-good download path
            // available if this version of macOS fails to prepare progress.
            close(out);close(err);
            progress.show("Downloading over USB…",null);
            return shell(args);
        }
        try {
            task.launch;
            while (task.isRunning) progress.pump();
            if (task.terminationStatus !== 0) {
                const data=$.NSData.dataWithContentsOfFile(errorPath);
                const detail=data?ObjC.unwrap($.NSString.alloc.initWithDataEncoding(data,$.NSUTF8StringEncoding)):"";
                throw Error(String(detail||"The USB helper could not download the recording.").trim().split(/\r?\n/).slice(-5).join("\n"));
            }
        } finally {close(out);close(err);}
    }

    function read(device, selected, index, format, dest, intervalOverride) {
        function same(a,b) {
            return a && b && ["filename","sample_count","interval_ms"].every(k => a[k] === b[k]);
        }
        const temp = shell(["/usr/bin/mktemp", "-d", "/tmp/km003c-app.XXXXXXXX"]).trim();
        const progress=progressWindow();
        try {
            let path = "";
            for (let attempt = 0; attempt < 2; attempt++) {
                path = temp + "/capture-" + attempt + ".json";
                progress.show(attempt?"Retrying USB download…":"Downloading "+selected.sample_count+" readings over USB…",null);
                try {
                    downloadWithProgress(route(device).concat(["download", "--index", index, "--format", "json", "--output", path,
                        "--expected-name=" + selected.filename, "--expected-samples=" + selected.sample_count,
                        "--expected-interval=" + selected.interval_ms]), temp, attempt, progress);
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
            let result=data;
            let ms=null;
            if (format === "csv") {
                progress.hide();
                ms=chooseInterval(parsed,intervalOverride);
                if(ms===null) return null;
                progress.show("Converting readings to CSV…",0);
                result=$(makeCsv(parsed,ms,(done,total)=>progress.show(
                    "Converting "+done+" of "+total+" readings…",100*done/total))).dataUsingEncoding($.NSUTF8StringEncoding);
            }
            progress.show("Saving the file…",100);
            if (!result.writeToFileOptionsError(dest, $.NSDataWritingWithoutOverwriting, null))
                throw Error("Could not save that file. Choose a writable location and a new filename.");
            return {count:parsed.samples.length,ms};
        } finally {
            progress.close();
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
                const recordings = entries.map((item, i) =>
                    (i+1)+". "+item.filename+"  ·  "+item.sample_count+" samples  ·  "+item.interval_ms+" ms");
                const meterLabel = "POWER-Z KM003C" + (device.serial ? " · Serial " + device.serial : "");
                while (true) {
                    const browse="Browse Meter Storage";
                    const choice = ui.chooseFromList(recordings.concat([browse]), {withTitle: title,
                        withPrompt: meterLabel + " — choose a saved recording.",
                        defaultItems: [recordings[0] || browse], okButtonName: "Continue", cancelButtonName: "Devices"});
                    if (!choice || !choice.length) break;
                    if (choice[0] === browse) {storage(entries,meterLabel);continue;}
                    const index = recordings.indexOf(choice[0]), item = entries[index];
                    if (!item) throw Error("The recording selection was not recognized.");
                    const formats=["Compatible CSV","CSV with Custom Interval","Raw JSON"];
                    const action=ui.chooseFromList(formats,{withTitle:title,withPrompt:"Export "+item.filename+".",
                        defaultItems:[formats[0]],okButtonName:"Continue",cancelButtonName:"Back"});
                    if (!action || !action.length) continue;
                    const format = action[0] === formats[2] ? "json" : "csv";
                    let override=null;
                    if (action[0]===formats[1]) {
                        try {override=customInterval(item.interval_ms);}
                        catch (error) {if (error.errorNumber===-128) continue; throw error;}
                    }
                    const name = safeName(item.filename) + (format === "json" ? "-raw.json" : "-converted.csv");
                    let destination;
                    try { destination = ui.chooseFileName({withPrompt:"Save the downloaded recording", defaultName:name}).toString(); }
                    catch (error) { if (error.errorNumber === -128) continue; throw error; }
                    const saved = read(device, item, index, format, destination, override);
                    if (saved) ask("Saved "+saved.count+" readings to "+destination+
                        (saved.ms===null?".":" using "+saved.ms/1000+" s per reading."), ["OK"], "OK");
                }
            } catch (error) {
                if (error.errorNumber !== -128)
                    ask(String(error.message || error) + "\n\nIf the USB connection failed, finish any active recording, close other meter apps, and reconnect the data cable before trying again.", ["OK"], "OK");
            }
        }
    } catch (error) {
        if (error.errorNumber !== -128)
            ask(String(error.message || error) + "\n\nIf the meter isn't detected, close other meter apps and reconnect with a known USB data cable.", ["OK"], "OK");
    }
}
