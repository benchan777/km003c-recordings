// Run by JavaScriptCore on the export queue. Only the native window owns UI.
// The host passes argument arrays directly to the bundled read-only USB helper.
const header = "Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)";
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
function meterInteger(x) {
    return Number.isInteger(x) && x >= -2147483648 && x <= 2147483647;
}
// CounterTrack on Android uses the same signed integer micro-units. Take
// magnitudes after subtraction so a direction change or crossing zero
// contributes once. Keep original samples and metadata untouched.
function counterTrack(raw, summary) {
    if(!raw.every(meterInteger))throw Error("The recording is missing a valid energy or capacity counter.");
    const values=[Math.abs(raw[0])], events=[];
    const last=raw.length-1;
    let adjusted=false;
    for(let i=1;i<=last;i++) {
        const before=raw[i-1], current=raw[i];
        const prior=Math.abs(before), now=Math.abs(current), step=Math.abs(current-before);
        const left=i>1?Math.abs(before-raw[i-2]):0;
        const right=i<last?Math.abs(raw[i+1]-current):0;
        const changedSign=before*current<0, descending=now<prior;
        const approachingZero=i>1 && prior<Math.abs(raw[i-2]);
        const nearZero=!changedSign && prior>=10 && !approachingZero && now*100<=prior*15;
        // Bridge a brief loss of readings that rebounds to the old level.
        let rebound=0;
        if(nearZero)for(let j=i+1;j<=Math.min(last,i+2);j++){
            if(before*raw[j]>0 && Math.abs(raw[j])*5>=prior*4){rebound=j;break;}
        }
        if(rebound){
            for(let j=i;j<rebound;j++)values[j]=values[i-1];
            values[rebound]=values[i-1]+Math.abs(raw[rebound]-before);
            adjusted=true;
            i=rebound;
            continue;
        }
        const reset=nearZero && i<last && Math.abs(raw[i+1])>=now && Math.abs(raw[i+1])*2<=prior;
        // Exclude a discontinuity only if it dwarfs both neighboring steps.
        const jump=(changedSign || descending) && step>8*Math.max(10,left,right);
        const increment=reset?now:(jump || (nearZero && i===last))?0:step;
        if(reset || jump || (descending && !approachingZero && i<last &&
            Math.abs(raw[i+1])<now && now>0 && Math.abs(raw[i+1])>0))events.push(i);
        values[i]=values[i-1]+increment;
        if(values[i]!==now)adjusted=true;
    }
    if(meterInteger(summary)){
        const end=Math.abs(summary), total=values[last];
        if(!last || (!adjusted && end>=values[last-1]))values[last]=end;
        else if(adjusted){
            const tail=Math.abs(summary-raw[last]);
            const lastStep=last?Math.abs(raw[last]-raw[last-1]):0;
            if(end>=total && total>Math.abs(raw[last]))values[last]=end;
            else if(tail<=8*Math.max(10,lastStep) && (end || !raw[last]))values[last]=total+tail;
        }
    }
    return {values,events};
}
function counterTracks(log) {
    const energy=counterTrack(log.samples.map(r=>r.energy_uwh),log.metadata.final_energy_uwh);
    const charge=counterTrack(log.samples.map(r=>r.charge_uah),log.metadata.final_charge_uah);
    const events=Array.from(new Set(energy.events.concat(charge.events))).sort((a,b)=>a-b);
    return {energy:energy.values,charge:charge.values,events};
}
function makeCsv(log, update, detected) {
    const meta = log.metadata;
    const ms = number(meta.interval_ms, "sample interval");
    if (!Number.isInteger(ms) || ms <= 0) throw Error("The meter did not save a valid interval. Try Raw JSON.");
    if (!Array.isArray(log.samples) || log.samples.length !== meta.sample_count || !log.samples.length)
        throw Error("The downloaded recording was empty or incomplete.");
    const tracks=detected || counterTracks(log);
    const csv = [header];
    log.samples.forEach((r, i) => {
        if (r.index !== i) throw Error("The recording has a missing or out-of-order reading.");
        const v = number(r.voltage_uv, "voltage") / 1000000;
        const a = number(r.current_ua, "current") / 1000000;
        const wh = (tracks.energy[i]/1000000).toFixed(6);
        const ah = (tracks.charge[i]/1000000).toFixed(6);
        const vd = Number(Math.abs(v).toFixed(3)), ad = Number(Math.abs(a).toFixed(3));
        csv.push([plain(vd), plain(ad), compact(vd * ad), ad ? compact(vd / ad) : "0",
                  wh, ah, i * ms].join(","));
        if (update && ((i + 1) % 256 === 0 || i + 1 === log.samples.length)) update(i + 1, log.samples.length);
    });
    return csv.join("\r\n") + "\r\n";
}

function devices() {
    const entries = JSON.parse(command(["devices"]).trim());
    if (!Array.isArray(entries) || !entries.every(d => typeof d.bus === "string" &&
        Number.isInteger(d.address) && (d.serial === null || typeof d.serial === "string")))
        throw Error("The USB helper returned an invalid device list.");
    return entries;
}
function route(device) {
    const args = ["--usb-bus=" + device.bus, "--usb-address=" + device.address];
    if (device.serial) args.push("--usb-serial=" + device.serial);
    return args;
}
function catalog(device) {
    const reply = command(route(device).concat(["metadata", "--json"])).trim().replace(/\r\n?/g, "\n");
    if (reply === "No offline logs are stored on the device.") return [];
    // Some releases print diagnostics above their JSON on stdout.
    const start = reply.indexOf("\n[") >= 0 ? reply.indexOf("\n[") + 1 : reply.indexOf("[");
    const entries = JSON.parse(reply.slice(start));
    if (!Array.isArray(entries)) throw Error("The meter did not return a recording list.");
    return entries;
}
// The helper filters on VID 5FC9 / PID 0063 before returning devices.
// Resolve the selected USB route again so About also works over a cached graph.
function usbDetails(selected) {
    const live=devices();
    let meter=live.find(d=>d.bus===selected.bus && d.address===selected.address &&
        (!selected.serial || d.serial===selected.serial));
    if(!meter && selected.serial) {
        const same=live.filter(d=>d.serial===selected.serial);
        if(same.length===1)meter=same[0];
    }
    if(!meter && live.length===1)meter=live[0];
    return {
        status:!live.length?"Disconnected":live.length===1?"Connected":live.length+" connected",
        serial:meter?meter.serial||"Unavailable":"—",
        route:meter?meter.bus+" / "+meter.address:"—"
    };
}

// Decimal KB and MB, rounded to hundredths after summing the raw counts.
function storageSize(bytes) {
    if(bytes<1000)return bytes+(bytes===1?" byte":" bytes");
    const kbHundredths=Math.round(bytes/10);
    const mb=kbHundredths>=100000;
    const hundredths=mb?Math.round(bytes/10000):kbHundredths;
    return (hundredths/100).toLocaleString(undefined,{maximumFractionDigits:2})+(mb?" MB":" KB");
}
function catalogInfo(entries) {
    const samples=entries.reduce((n,r)=>n+r.sample_count,0);
    return {entries,records:entries.map(rowInfo),summary:{
        recordings:entries.length.toLocaleString("en-US"),
        readings:samples.toLocaleString("en-US"),
        size:storageSize(samples*16)
    }};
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
        size:storageSize(item.sample_count*16),
        limit:item.max_samples>0 ? item.max_samples.toLocaleString("en-US") : "Unknown",
        reported:Number.isFinite(item.recorded_duration_seconds)?item.recorded_duration_seconds+" s":"Unknown"};
}
function command(args) {
    const reply=kmRun(args.map(String));
    if (reply.error) {
        // The bundled USB helper classifies recoverable errors in shared Rust.
        const tag = /^(KM_TIMEOUT|KM_REFUSED|KM_STALE)\|/.exec(reply.error);
        const issue = Error(tag ? reply.error.slice(tag[0].length) : reply.error);
        if (tag) issue.code = tag[1];
        throw issue;
    }
    return reply.output;
}
function same(a,b) {
    return a && b && ["filename","sample_count","interval_ms"].every(k => a[k] === b[k]);
}
// Only a final total discrepancy is reviewable. Never synthesize, scale or
// reserialize raw readings. Save the unmodified helper response on approval.
function validateRaw(log) {
    const meta=log.metadata;
    if(!meterInteger(meta.final_charge_uah) || !meterInteger(meta.final_energy_uwh))
        throw Error("The recording summary is missing valid counters.");
    for(let i=0;i<log.samples.length;i++){
        const r=log.samples[i];
        if(!r || r.index!==i || !meterInteger(r.current_ua) || !meterInteger(r.voltage_uv) ||
           !meterInteger(r.charge_uah) || !meterInteger(r.energy_uwh))
            throw Error("The recording has an invalid or out-of-order reading.");
    }
}
function reviewRaw(log) {
    validateRaw(log);
    const meta=log.metadata;
    const last=log.samples[log.samples.length-1];
    if(last.charge_uah===meta.final_charge_uah && last.energy_uwh===meta.final_energy_uwh)return true;
    if(!kmStage("Final totals differ",0,0))return false;
    const totals=(q,e)=>q.toLocaleString("en-US")+" µAh   ·   "+e.toLocaleString("en-US")+" µWh";
    return kmConfirm("Last reading    "+totals(last.charge_uah,last.energy_uwh)+"\n"+
        "Meter summary    "+totals(meta.final_charge_uah,meta.final_energy_uwh)+"\n"+
        "Save both sets of totals unchanged in the JSON file?");
}

function download(job) {
    const graph=job.kind==="graph";
    const rawGraph=graph && job.rawGraph;
    const device=job.device, csv=!rawGraph && (graph || job.csv), selected=job.item;
    let current=selected, slot=job.index, updated=null, retried=false, refreshed=false;
    for(let attempt=0;attempt<3;attempt++) {
        if((csv || graph) && !(current.interval_ms>0))throw Error("The meter did not save a valid interval. Try Raw JSON.");
        kmStage(attempt?"Reconnecting to meter":"Checking recording",0,current.sample_count);
        let original;
        try {
            // A retry launches a fresh helper and starts from byte zero using
            // the original single request, even if some blocks were received.
            original=command(route(device).concat(["download","--progress"],retried?[]:["--block-reads"],
                csv?["--for-csv"]:["--review-counters"],
                ["--index",slot,"--format","json","--expected-name="+current.filename,
                 "--expected-samples="+current.sample_count,"--expected-interval="+current.interval_ms]));
        } catch(e) {
            if(attempt===2)throw e;
            if(!refreshed && e.code==="KM_STALE") {
                refreshed=true;
                kmStage("Refreshing recording list",0,0);
                const fresh=catalog(device); updated=fresh;
                const matches=[];
                fresh.forEach((r,i)=>{if(r.filename===selected.filename)matches.push(i);});
                if(matches.length!==1)throw Error("The recording is no longer uniquely listed. Refresh the meter and try again.");
                slot=matches[0];
                const next=fresh[slot];
                if(!same(next,current) && !kmConfirm(current.filename+" changed from "+current.sample_count+
                   " readings at "+current.interval_ms/1000+" s to "+next.sample_count+" at "+next.interval_ms/1000+
                   " s. "+(graph?"View":"Export")+" the updated recording?"))return {cancelled:true};
                current=next;
                continue;
            }
            const timeout=e.code==="KM_TIMEOUT";
            if(!retried && (timeout || e.code==="KM_REFUSED")) {
                retried=true;
                kmStage(timeout?"USB timed out. Retrying…":"Retrying with one USB request…",0,0);
                kmDelay();
                continue;
            }
            throw e;
        }
        kmStage("Checking readings",current.sample_count,current.sample_count);
        const parsed=JSON.parse(original);
        if(!same(parsed.metadata,current) || !Array.isArray(parsed.samples) ||
           parsed.samples.length!==current.sample_count || !parsed.samples.length)
            throw Error("The recording changed or the transfer was incomplete.");
        let text=original;
        const tracks=graph?counterTracks(parsed):undefined;
        if(rawGraph)validateRaw(parsed);
        else if(csv){
            kmStage("Converting to CSV",0,current.sample_count);
            text=makeCsv(parsed,(n,total)=>{
                if(!kmStage("Converting to CSV",n,total))throw Error("Export cancelled.");
            },tracks);
        }
        else if(!reviewRaw(parsed))return {cancelled:true};
        const issue=rawGraph?kmRawGraph(original,tracks.events):graph?kmGraph(text,tracks.events):kmSave(text);
        if(issue)throw Error(issue);
        const result={count:current.sample_count,ms:current.interval_ms,index:slot};
        return updated?Object.assign(result,catalogInfo(updated)):result;
    }
    throw Error("The transfer could not be completed.");
}
function performJob(input) {
    try {
        const job=JSON.parse(input);
        if(job.kind==="saveGraphCSV"){
            const issue=kmSave(makeCsv(JSON.parse(job.rawLog)));
            return JSON.stringify(issue?{error:issue}:{});
        }
        if(job.kind==="about")return JSON.stringify(usbDetails(job.device||{}));
        if(job.kind==="devices"){
            return JSON.stringify({devices:devices().map(d=>{
                d.label=d.serial?"Serial "+d.serial:"USB address "+d.address;
                return d;
            })});
        }
        if(job.kind==="catalog"){
            const entries=catalog(job.device);
            return JSON.stringify(catalogInfo(entries));
        }
        if(job.kind==="export" || job.kind==="graph")return JSON.stringify(download(job));
        throw Error("Unknown command");
    } catch(e) {
        return JSON.stringify({error:String(e.message||e).replace(/\s+/g," ").trim().slice(0,260)});
    }
}
