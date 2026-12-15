// Run the app flow against the native window's JSON protocol without accessing USB.
const fs=require("node:fs"),vm=require("node:vm"),assert=require("node:assert/strict");
const source=fs.readFileSync("Native.js","utf8");
function exercise(stopAt) {
    const files=new Map(), path="/Apps/KM003C.app/Contents/MacOS/offline-log";
    let step=0, scans=0;
    const $=s=>({dataUsingEncoding:()=>({writeToFileOptionsError(f){files.set(f,s);return true;}})});
    $.NSFileManager={defaultManager:{isExecutableFileAtPath:p=>p===path,removeItemAtPathError(){}}};
    const ui={
        displayDialog(text){assert.fail("Unexpected dialog "+text);},
        doShellScript(command){
            const args=Array.from(command.matchAll(/'([^']*)'/g),m=>m[1]);
            if(args[0].endsWith("mktemp"))return "/tmp/preview";
            if(args[1]==="devices")return JSON.stringify(scans++===0?[]:[
                {address:12,bus:"a",serial:"one"},{address:33,bus:"b",serial:"two"}
            ]);
            if(args.includes("metadata")){
                assert(args.includes("--usb-serial=two"));
                if(scans===2)return "No offline logs are stored on the device.";
                return JSON.stringify([{filename:"test.d",sample_count:6,max_samples:10000,interval_ms:1000,recorded_duration_seconds:6}]);
            }
            assert(args[0].endsWith("recordings-ui"));
            const req=JSON.parse(files.get(args[1]));
            const windows=["Power-Z Meters","Power-Z Meters","Saved Recordings","Power-Z Meters","Saved Recordings","Meter Storage","Saved Recordings"];
            const actions=["Refresh","List Recordings","Back to Devices","List Recordings","Browse Storage","Back","Quit"];
            const i=step++;
            assert.equal(req.heading,windows[i]);
            if(i===0||i===2)assert.equal(req.rows.length,0);
            if(i===3)assert.equal(req.initial,1);
            if(i>=4)assert.deepEqual(req.presentation.records[0],{name:"test.d",readings:"6",interval:"1 s",duration:"5s",limit:"10,000",size:"96 bytes",reported:"6 s"});
            if(i===6)assert.equal(req.presentation.format,1);
            return JSON.stringify({action:i===stopAt?"Quit":actions[i],index:i===1||i===3?1:req.rows.length?0:-1,format:1});
        }
    };
    const scope=vm.createContext({ObjC:{import(){}},Application:{currentApplication:()=>ui},$});
    vm.runInContext(source,scope);
    scope.run([path]);
    assert.equal(step,stopAt+1);
}
for(let stop=0;stop<7;stop++)exercise(stop);
console.log("Disconnected, multiple meters, empty catalog, storage, format retention and Quit verified.");
