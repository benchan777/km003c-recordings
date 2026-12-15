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
    let appIcon=null;
    try {
        const path=String(cli).replace(/\/[^/]+$/,"/../Resources/AppIcon.icns");
        appIcon=$.NSImage.alloc.initWithContentsOfFile(path);
        if (appIcon) $.NSApplication.sharedApplication.applicationIconImage=appIcon;
    } catch (_) {}
    const fm = $.NSFileManager.defaultManager;
    function ask(message, buttons, defaultButton) {
        return ui.displayDialog(message, {withTitle:title, buttons, defaultButton}).buttonReturned;
    }
    // The native picker owns its own window and can stay open indefinitely.
    // Service the script's run loop while waiting for its small JSON reply.
    function runPicker(executable, path) {
        let task, pipe;
        try {
            task=$.NSTask.alloc.init;
            pipe=$.NSPipe.pipe;
            task.launchPath=executable;
            task.arguments=$([path]);
            task.standardOutput=pipe;
        } catch (_) { return shell([executable,path]); }
        task.launch;
        while (task.isRunning) {
            try { $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.05)); }
            catch (_) { $.NSThread.sleepForTimeInterval(0.05); }
        }
        if (task.terminationStatus!==0) throw Error("Could not open the selection window.");
        const reply=pipe.fileHandleForReading.readDataToEndOfFile;
        return ObjC.unwrap($.NSString.alloc.initWithDataEncoding(reply,$.NSUTF8StringEncoding));
    }
    function failure(label, error) {
        const message=String(error.message || error).replace(/\s+/g," ").trim();
        return label+" — "+(message.length>260 ? message.slice(0,257)+"…" : message);
    }
    // Choices are data in a picker. Commands live on labeled buttons below it.
    function picker(heading, detail, label, items, initial, buttons, back, presentation) {
        const fallback = () => {
            // Preserve separate action buttons even on Macs where the accessory
            // controls cannot be initialized through the scripting bridge.
            const action = ask(heading + "\n\n" + detail,buttons,buttons[0]);
            if (action !== buttons[0] || !items.length) return {action,index:initial};
            const pick = ui.chooseFromList(items,{withTitle:heading,withPrompt:label,
                defaultItems:[items[initial] || items[0]],okButtonName:buttons[0],cancelButtonName:back});
            return pick && pick.length ? {action,index:items.indexOf(pick[0])} : {action:back,index:-1};
        };
        if (["Power-Z Meters","Saved Recordings","Meter Storage"].includes(heading)) {
            let temp = "";
            try {
                temp=shell(["/usr/bin/mktemp","-d","/tmp/km003c-picker.XXXXXXXX"]).trim();
                const request={heading,detail,label,rows:items,initial,buttons,back,presentation:presentation||{},
                    icon:String(cli).replace(/\/[^/]+$/,"/../Resources/AppIcon.icns")};
                const path=temp+"/picker.json";
                if (!$(JSON.stringify(request)).dataUsingEncoding($.NSUTF8StringEncoding)
                     .writeToFileOptionsError(path,$.NSDataWritingWithoutOverwriting,null))
                    throw Error("Could not prepare the recording list.");
                const executable=String(cli).replace(/\/[^/]+$/,"/recordings-ui");
                const picked=JSON.parse(runPicker(executable,path));
                if (picked.action==="Quit") return picked;
                if (!buttons.includes(picked.action)||!Number.isInteger(picked.index)||
                    picked.index < -1 || picked.index >= Math.max(1,items.length))
                    throw Error("The recording window returned an invalid selection.");
                return picked;
            } catch (_) {return fallback();}
            finally {
                try {if(temp) $.NSFileManager.defaultManager.removeItemAtPathError(temp,null);} catch (_) {}
            }
        }
        let alert, dropdown;
        try {
            alert=$.NSAlert.alloc.init;
            alert.messageText=heading;
            try {if (appIcon) alert.icon=appIcon;} catch (_) {}
            alert.informativeText=detail;
            if (items.length) {
                const content=$.NSView.alloc.initWithFrame($.NSMakeRect(0,0,375,52));
                const titleLabel=$.NSTextField.alloc.initWithFrame($.NSMakeRect(0,31,375,17));
                titleLabel.stringValue=label;
                titleLabel.editable=false; titleLabel.selectable=false;
                titleLabel.bezeled=false; titleLabel.drawsBackground=false;
                dropdown=$.NSPopUpButton.alloc.initWithFramePullsDown($.NSMakeRect(0,0,375,28),false);
                dropdown.addItemsWithTitles($(items));
                dropdown.selectItemAtIndex(Math.max(0,Math.min(initial,items.length-1)));
                content.addSubview(titleLabel);content.addSubview(dropdown);
                alert.accessoryView=content;
            }
            buttons.forEach(name=>{
                const button=alert.addButtonWithTitle(name);
                if(name===back) button.keyEquivalent="\u001b";
            });
            try {$.NSApplication.sharedApplication.activateIgnoringOtherApps(true);} catch (_) {}
        } catch (_) {return fallback();}
        const response=Number(alert.runModal)-1000;
        return {action:buttons[response]||back,index:dropdown?Number(dropdown.indexOfSelectedItem):-1};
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
        if (recorded <= 0) throw Error("No recorded interval. Choose CSV with Custom Interval.");
        const evidence = intervalEvidence(log);
        if (!evidence || Math.abs(evidence.ms-recorded) <= 0.20*Math.max(evidence.ms,recorded)) return recorded;
        const suggested = "Use " + evidence.ms/1000 + " s";
        const result = ask("The meter reports " + recorded/1000 + " s per reading, but its stored charge and energy suggest " +
            evidence.ms/1000 + " s. Choose the interval used when you recorded this session.",
            ["Cancel","Use Meter Interval",suggested],suggested);
        if (result === "Cancel") return null;
        return result === suggested ? evidence.ms : recorded;
    }
    // The native view receives data directly, independent of fallback list text.
    function rowInfo(item) {
        const intervals=Math.max(0,item.sample_count-1);
        const ms=item.interval_ms;
        const seconds=ms>0 ? Math.floor(intervals*ms/1000) : 0;
        const h=Math.floor(seconds/3600), m=Math.floor(seconds/60)%60, sec=seconds%60;
        const duration=ms>0 ? (h?h+"h ":"")+(h||m?m+"m ":"")+sec+"s" : "Unknown";
        return {name:item.filename, readings:item.sample_count.toLocaleString("en-US"),
            interval:ms>0 ? ms/1000+" s" : "Unknown", duration,
            size:(item.sample_count*16).toLocaleString("en-US")+" bytes",
            limit:item.max_samples>0 ? item.max_samples.toLocaleString("en-US") : "Unknown",
            reported:Number.isFinite(item.recorded_duration_seconds)?item.recorded_duration_seconds+" s":"Unknown"};
    }
    function storage(entries, meter) {
        const rows = entries.map((e,i) => (i+1)+". "+e.filename+"  ·  "+e.sample_count+" readings");
        if (!rows.length) {
            ask(meter+" / Recordings\n\nNo saved recordings in the meter’s catalog.",["OK"],"OK");
            return;
        }
        let index=0;
        while (true) {
            const picked=picker("Meter Storage",
                meter+" / Recordings\n"+entries.length+" saved entries. This is the meter’s read-only catalog.",
                "Saved recording",rows,index,["Details","Back"],"Back",{meter,records:entries.map(rowInfo)});
            if (picked.action==="Quit") return "Quit";
            if (picked.action!=="Details") return;
            index=picked.index;
            const item=entries[index];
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
        // Both paths use JSON on disk. Only the app's CSV converter derives its own totals.
        const mode = format === "csv" ? ["--for-csv"] : [];
        const temp = shell(["/usr/bin/mktemp", "-d", "/tmp/km003c-app.XXXXXXXX"]).trim();
        const progress=progressWindow();
        try {
            let path="", current=selected, slot=index, retriedTimeout=false, refreshed=false;
            for (let attempt=0; attempt<3; attempt++) {
                path=temp+"/capture-"+attempt+".json";
                const label=retriedTimeout&&!refreshed?"Retrying USB download…":"Downloading "+current.sample_count+" readings over USB…";
                progress.show(label,null);
                try {
                    downloadWithProgress(route(device).concat(["download"],mode,["--index",slot,"--format","json","--output",path,
                        "--expected-name="+current.filename,"--expected-samples="+current.sample_count,
                        "--expected-interval="+current.interval_ms]), temp, attempt, progress);
                    break;
                } catch(e) {
                    const message=String(e.message||e);
                    if (attempt>=2) throw e;
                    if (!refreshed && /selected recording (?:changed|is no longer in the list)/i.test(message)) {
                        refreshed=true;
                        progress.show("Refreshing the recording list…",null);
                        const fresh=catalog(device);
                        const matches=[];
                        fresh.forEach((row,i)=>{if(row.filename===selected.filename)matches.push(i);});
                        if (matches.length!==1) throw Error("The meter no longer lists a unique recording named "+selected.filename+
                            ". Go back to the meter list and choose the recording again.");
                        const next=fresh[matches[0]];
                        if (!same(current,next)) {
                            progress.hide();
                            const answer=ask(current.filename+" changed from "+current.sample_count+" to "+next.sample_count+
                                " readings (reported interval "+current.interval_ms/1000+" s → "+next.interval_ms/1000+" s). "+
                                "Export the latest version of this recording?",["Cancel","Export Updated Recording"],"Export Updated Recording");
                            if(answer!=="Export Updated Recording")return null;
                        }
                        current=next;
                        slot=matches[0];
                        continue;
                    }
                    if (!retriedTimeout && /time\s*out|timed\s*out|elapsed\(/i.test(message)) {
                        retriedTimeout=true;
                        shell(["/bin/sleep","1"]);
                        continue;
                    }
                    throw e;
                }
            }
            const data = $.NSData.dataWithContentsOfFile(path);
            if (!data || !data.length || data.length > 16777216) throw Error("No usable recording was downloaded.");
            const original = ObjC.unwrap($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding));
            const parsed = JSON.parse(original);
            if (!same(parsed.metadata, current) || !Array.isArray(parsed.samples) ||
                parsed.samples.length !== current.sample_count || !parsed.samples.length)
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
        let selectedKey = null, deviceStatus = "";
        const key = d => d.serial ? "serial:" + d.serial + ":" + d.bus + ":" + d.address : d.bus + ":" + d.address;

        while (true) {
            // Only enumerate USB descriptors during launch and refresh.
            // The chosen device is opened only when List Recordings is pressed.
            const connected = devices();
            if (!connected.length) {
                const empty=picker("Power-Z Meters","No KM003C detected. Connect the meter’s HID port using a USB data cable.",
                    "",[],0,["Refresh","Quit"],"Quit");
                if (empty.action !== "Refresh") return;
                continue;
            }
            const labels=connected.map((device,i)=>(i+1)+". POWER-Z KM003C"+
                (device.serial ? "  ·  Serial "+device.serial : "  ·  USB address "+device.address));
            const preferred=connected.findIndex(d=>key(d)===selectedKey);
            const picked=picker("Power-Z Meters",deviceStatus || "Choose a connected meter to see the recordings saved on it.",
                "Detected meter",labels,Math.max(0,preferred),["List Recordings","Refresh","Quit"],"Quit",
                {status:deviceStatus,devices:connected.map(d=>d.serial?"Serial "+d.serial:"USB address "+d.address)});
            deviceStatus="";
            if (picked.action==="Quit") return;
            if (picked.action==="Refresh") continue;
            const device=connected[picked.index];
            if (!device) throw Error("The selected meter was not recognized.");
            selectedKey = key(device);
            // Keep the current catalog until the user switches devices or returns.
            try {
                const entries = catalog(device);
                const recordings = entries.map((item, i) =>
                    (i+1)+". "+item.filename+"  ·  "+item.sample_count+" samples  ·  "+(item.interval_ms>0 ? item.interval_ms/1000+" s" : "Unknown"));
                const meterLabel = "POWER-Z KM003C" + (device.serial ? " · Serial " + device.serial : "");
                const formats=["Compatible CSV","CSV with Custom Interval","Raw JSON"];
                const records=entries.map(rowInfo);
                let savedIndex=0, exportStatus="", selectedFormat=0;
                while (true) {
                    if (!recordings.length) {
                        const empty=picker("Saved Recordings",meterLabel+" has no saved recordings.",
                            "",[],0,["Back to Devices"],"Back to Devices",{meter:meterLabel});
                        if (empty.action==="Quit") return;
                        break;
                    }
                    const detail=exportStatus || (recordings.length+
                        " recordings. Choose one to export, or browse the meter’s read-only catalog.");
                    const choice=picker("Saved Recordings",meterLabel+"\n"+detail,
                        "Recording",recordings,savedIndex,["Export…","Browse Storage","Back to Devices"],"Back to Devices",
                        {meter:meterLabel,formats,records,status:exportStatus,format:selectedFormat});
                    if (choice.action==="Quit") return;
                    if (choice.action==="Back to Devices") break;
                    if (Number.isInteger(choice.format) && formats[choice.format]) selectedFormat=choice.format;
                    exportStatus="";
                    savedIndex=Math.max(0,choice.index);
                    if (choice.action==="Browse Storage") {if(storage(entries,meterLabel)==="Quit") return;continue;}
                    const index=choice.index, item=entries[index];
                    if (!item) throw Error("The recording selection was not recognized.");
                    exportStatus="";
                    try {
                        const formatChoice=Number.isInteger(choice.format) && formats[choice.format] ?
                            {action:"Continue",index:choice.format} : picker("Export " + item.filename,
                            "Compatible CSV uses the reported interval and checks it against the stored counters. Choose a custom interval to override it.",
                            "File format",formats,0,["Continue","Back"],"Back");
                        if (formatChoice.action!=="Continue"||!formats[formatChoice.index]) continue;
                        const action=[formats[formatChoice.index]];
                        const format=action[0]===formats[2]?"json":"csv";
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
                        // Avoid a second modal dialog after closing the progress panel.
                        // Return directly to the native recordings window with a status line.
                        if (saved) {
                            const basename=String(destination).split("/").pop() || name;
                            const file=basename.length>56 ? basename.slice(0,40)+"…"+basename.slice(-13) : basename;
                            exportStatus="Saved "+saved.count.toLocaleString("en-US")+" readings to "+file+
                                (saved.ms===null?".":" ("+saved.ms/1000+" s per reading).");
                        }
                    } catch (error) {
                        // Stay on the same row. Avoid a modal and a fresh USB scan.
                        if (error.errorNumber !== -128)
                            exportStatus=failure("Export failed for "+item.filename,error);
                    }
                }
            } catch (error) {
                if (error.errorNumber !== -128)
                    deviceStatus=failure("Could not read meter",error);
            }
        }
    } catch (error) {
        if (error.errorNumber !== -128)
            ask(String(error.message || error) + "\n\nIf the meter isn't detected, close other meter apps and reconnect with a known USB data cable.", ["OK"], "OK");
    }
}
