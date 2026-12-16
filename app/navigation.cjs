const assert=require("node:assert/strict"),fs=require("node:fs"),vm=require("node:vm");
const code=fs.readFileSync(__dirname+"/Native.js","utf8");
const meter={address:18,bus:"2",serial:"0003"}, other={address:9,bus:"4",serial:null};
const recordings=[{filename:"A04.d",sample_count:4376,interval_ms:1000,max_samples:10000}];
let output="[]";
const c=vm.createContext({kmRun:()=>({output})});
vm.runInContext(code,c);
const perform=kind=>JSON.parse(c.performJob(JSON.stringify({kind,device:meter})));
assert.deepEqual(perform("devices").devices,[]);
output=JSON.stringify([meter,other]);
assert.deepEqual(perform("devices").devices.map(d=>d.label),["Serial 0003","USB address 9"]);
output="No offline logs are stored on the device.";
assert.deepEqual(perform("catalog"),{entries:[],records:[],summary:{recordings:"0",readings:"0",size:"0 bytes"}});
output="info\n"+JSON.stringify(recordings);
const list=perform("catalog");assert.deepEqual(list.entries,recordings);
assert.equal(list.records[0].duration,"1h 12m 55s");
assert.equal(list.records[0].interval,"1 s");
assert.equal(list.records[0].readings,"4,376");
assert.deepEqual(list.summary,{recordings:"1",readings:"4,376",size:"70.02 KB"});
assert.equal(list.records[0].size,"70.02 KB");
output=JSON.stringify([...recordings,...recordings]);
assert.deepEqual(perform("catalog").summary,{recordings:"2",readings:"8,752",size:"140.03 KB"});
output=JSON.stringify([6,7681,545,4376,1126].map(sample_count=>({...recordings[0],sample_count})));
assert.deepEqual(perform("catalog").summary,{recordings:"5",readings:"13,734",size:"219.74 KB"});
for(const [n,label] of [[96,"96 bytes"],[999,"999 bytes"],[1000,"1 KB"],[999984,"999.98 KB"],
    [1000000,"1 MB"],[65535*16,"1.05 MB"],[16000000,"16 MB"]])assert.equal(c.storageSize(n),label);
output="[]";assert.deepEqual(perform("about"),{status:"Disconnected",serial:"—",route:"—"});
output=JSON.stringify([other,meter]);
assert.deepEqual(perform("about"),{status:"2 connected",serial:"0003",route:"2 / 18"});
output=JSON.stringify([other,{...meter,address:25}]);
assert.equal(perform("about").route,"2 / 25");
output=JSON.stringify([other]);
assert.deepEqual(perform("about"),{status:"Connected",serial:"Unavailable",route:"4 / 9"});
output="bad data";assert(perform("about").error);assert(perform("catalog").error);assert(perform("devices").error);
// Guard the lifecycle and background dispatch while cross-building the UI.
const picker=fs.readFileSync(__dirname+"/Picker.m","utf8");
assert.equal(picker.match(/self.window\s*=/g).length,1);
assert.equal(picker.match(/makeKeyAndOrderFront:/g).length,1);
assert(!/orderOut:|runModal|waitUntilExit|NSApp stop|NSTask/.test(picker));
assert.equal(picker.match(/setFrame:/g).length,1);
assert(picker.includes("if(entering)[self applyPageFrame]"));
assert(!picker.includes("setFrameAutosaveName:"));
assert(picker.includes("dispatch_async(dispatch_get_global_queue") && picker.includes("[job execute:request]"));
console.log("Device list, empty and populated catalogs, duration and window lifecycle checks passed.");

// The monitor must be armed for both events and must not disturb a foreground task.
const usb=fs.readFileSync(__dirname+"/USBMonitor.h","utf8");
for (const event of ["kIOTerminatedNotification","kIOFirstMatchNotification"])
    assert(usb.includes("watch:"+event));
assert(usb.includes("KMDrainUSB(*iterator)") && usb.includes("KMDrainUSB(iterator)"));
assert(usb.includes("@0x5fc9") && usb.includes("@0x0063"));
assert(picker.includes("[self watchUSB]"));
const passive=picker.slice(picker.indexOf("- (void)checkUSB"), picker.indexOf("- (void)applicationDidBecomeActive"));
assert(passive.includes("self.job || self.window.attachedSheet"));
assert(passive.includes("self.finished || self.catalogView"));
assert(passive.includes("revision!=self.usbRevision || ticket!=self.loadTicket"));
assert(passive.includes("if(!self.devices && index!=NSNotFound){") && passive.includes("[self updateToolbar]"));
assert(picker.includes("if(self.usbPending)[self scheduleUSBCheck:0]"));
assert(!passive.includes("[self scan]"));
for(const attached of [[],[meter],[meter,other],[other],[],[meter]]) {
    output=JSON.stringify(attached);
    assert.deepEqual(perform("devices").devices.map(x=>x.address),attached.map(x=>x.address));
}
console.log("Simulated device changes and USB monitor source guards passed.");

// A shipped app must show its own version first, with no missing builds.
const info=fs.readFileSync(__dirname+"/Info.plist","utf8");
const notes=fs.readFileSync(__dirname+"/ReleaseHistory.h","utf8");
const releases=[...notes.matchAll(/@\[@"([\d.]+)", @(\d+), @"([^"]+)",\s*@"([^"]+)"\]/g)];
const installed=info.match(/CFBundleShortVersionString<\/key>\s*<string>([^<]+)/)[1];
const build=Number(info.match(/CFBundleVersion<\/key>\s*<string>(\d+)/)[1]);
assert.equal(releases.length,build);
assert.equal(releases[0][1],installed);
assert.equal(releases.at(-1)[1],"1.0");
assert.equal(new Set(releases.map(r=>r[1])).size,build);
releases.forEach((r,i)=>assert.equal(Number(r[2]),build-i));
assert(picker.includes("@selector(showHistory:)") && picker.includes("@selector(backToAbout:)"));
console.log("Verified "+build+" Mac releases in newest-first order.");

const graphSource=fs.readFileSync(__dirname+"/GraphView.h","utf8");
assert.doesNotMatch(graphSource,/Previous sample|Next sample|_previous|_next/);
assert.match(graphSource,/keyCode==123.*step:-1/);
assert.match(graphSource,/keyCode==124.*step:1/);
// AppKit runs on macOS. Check both entry points and the unchanged-list
// guard used when returning to the meter picker.
const single=picker.slice(picker.indexOf("- (BOOL)openSingleMeter"),picker.indexOf("- (void)scan {"));
assert(single.includes("self.meters.count!=1") && single.includes("self.window.attachedSheet || self.job"));
assert(single.includes("self.device=self.meters.firstObject") && single.includes('@"kind":@"catalog"'));
assert(picker.includes('BOOL changed=![self.meters isEqual:reply[@"devices"]]'));
assert(picker.includes("if(changed && [self openSingleMeter])return;"));
assert(passive.includes("if(!next || [next isEqual:self.meters])return;"));
assert(passive.includes("if(![self openSingleMeter])[self render];"));
console.log("Startup, hot-plug and picker return source guards passed.");
