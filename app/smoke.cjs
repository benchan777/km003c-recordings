const vm=require('node:vm'), fs=require('node:fs'), assert=require('node:assert/strict');
const files=new Map(), traces=[], names=["A02-converted.csv","A02-raw.json"];
const exe="/app/MacOS/offline-log";
const samples=Array.from({length:7681},(_,i)=>({index:i,voltage_uv:10000000,current_ua:1000000,
    charge_uah:Math.round(i*1000000/3600),energy_uwh:Math.round(i*10000000/3600)}));
const selected={filename:"A02.d",sample_count:samples.length,interval_ms:1000};
const entries=[{filename:"A01.d",sample_count:30,interval_ms:1000},selected];
let seq=0, exportCount=0, count=0;
function wrap(s){return {s,length:s.length,writeToFileOptionsError(path){assert(!files.has(path));files.set(path,s);return true;}};}
const $=s=>({dataUsingEncoding:()=>wrap(s)});
Object.assign($,{
    NSFileManager:{defaultManager:{isExecutableFileAtPath:p=>p===exe,removeItemAtPathError(){}}},
    NSData:{dataWithContentsOfFile:p=>files.has(p)?wrap(files.get(p)):null},
    NSString:{alloc:{initWithDataEncoding:d=>d.s}},
    NSUTF8StringEncoding:4,NSDataWritingWithoutOverwriting:2,
    NSAlert:{alloc:{get init(){let pop;return {
       set accessoryView(v){pop=v.pop;}, addButtonWithTitle(){return {};},
       get runModal(){pop.which=exportCount===0?0:2;return 1000;}
    };}}},
    NSView:{alloc:{initWithFrame:()=>({addSubview(v){if(v.isPopup)this.pop=v;}})}},
    NSTextField:{alloc:{initWithFrame:()=>({})}},
    NSPopUpButton:{alloc:{initWithFramePullsDown:()=>({isPopup:true,addItemsWithTitles(){},
       selectItemAtIndex(i){this.which=i;},get indexOfSelectedItem(){return this.which;}})}},
    NSMakeRect:(...a)=>a
});
const ui={
    displayDialog(message){assert.fail("Unexpected modal after save or during normal export: "+message);},
    chooseFileName(o){assert.equal(o.defaultName,names[exportCount]);return "/Users/test/Desktop/"+names[exportCount++];},
    doShellScript(cmd){
        const args=Array.from(cmd.matchAll(/'([^']*)'/g),a=>a[1]);
        if(args[0]==="/usr/bin/mktemp") return "/tmp/mock"+(++seq);
        if(args[1]==="devices") return JSON.stringify([{bus:"usb0",address:1,serial:"123"}]);
        if(args.includes("metadata")) return JSON.stringify(entries);
        if(args.includes("download")){
            assert(args.includes("--expected-name=A02.d"));assert.equal(args[args.indexOf("--index")+1],"1");
            files.set(args[args.indexOf("--output")+1],JSON.stringify({metadata:selected,samples}));
            return "";
        }
        if(args[0].endsWith("recordings-ui")){
            const req=JSON.parse(files.get(args[1]));
            traces.push(req.heading);
            let action,index=0;
            if(req.heading==="Power-Z Meters") action=count===3?"Quit":"List Recordings";
            else{
                assert.equal(req.heading,"Saved Recordings");
                assert.equal(req.rows.length,2);assert(req.rows[1].includes("A02.d"));
                if(count===1) assert.match(req.detail,/Saved 7,681 readings to A02-converted\.csv \(1 s per reading\)\./);
                if(count===2) assert.match(req.detail,/Saved 7,681 readings to A02-raw\.json\./);
                assert.equal(req.initial,count===0?0:1);
                index=1;action=count++<2?"Export…":"Back to Devices";
            }
            return JSON.stringify({action,index});
        }
        assert.fail("Unhandled shell: "+cmd);
    }
};
const code=fs.readFileSync('Native.js','utf8');
const scope=vm.createContext({ObjC:{import(){},unwrap:s=>s},Application:{currentApplication:()=>ui},$});
vm.runInContext(code,scope);
scope.run([exe]);
assert.equal(exportCount,2);
assert.deepEqual(traces,["Power-Z Meters","Saved Recordings","Saved Recordings","Saved Recordings","Power-Z Meters"]);
const csv=files.get("/Users/test/Desktop/"+names[0]).trim().split("\r\n");
assert.equal(csv.length,7682);
assert.equal(csv.at(-1).split(",").at(-1),"7680000");
assert.equal(csv.at(-1).split(",")[4],"21.333333");
assert.equal(JSON.parse(files.get("/Users/test/Desktop/"+names[1])).samples.length,7681);
console.log("Two consecutive exports return to the full recordings list without a completion modal; CSV/Raw JSON contents verified.");
