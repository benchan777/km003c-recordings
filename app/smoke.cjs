const vm=require('node:vm'), fs=require('node:fs'), assert=require('node:assert/strict');
const files=new Map(), traces=[], names=["A02-converted.csv","A02-converted.csv","A02-raw.json"];
const exe="/app/MacOS/offline-log";
const samples=Array.from({length:7681},(_,i)=>({index:i,voltage_uv:10000000,current_ua:1000000,
    charge_uah:Math.round(i*1000000/3600),energy_uwh:Math.round(i*10000000/3600)}));
const selected={filename:"A02.d",sample_count:samples.length,interval_ms:1000};
const entries=[{filename:"A01.d",sample_count:30,interval_ms:1000},selected];
let failed=false;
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
       get runModal(){assert(!process.env.INLINE);pop.which=exportCount===2?1:0;return 1000;}
    };}}},
    NSView:{alloc:{initWithFrame:()=>({addSubview(v){if(v.isPopup)this.pop=v;}})}},
    NSTextField:{alloc:{initWithFrame:()=>({})}},
    NSPopUpButton:{alloc:{initWithFramePullsDown:()=>({isPopup:true,addItemsWithTitles(){},
       selectItemAtIndex(i){this.which=i;},get indexOfSelectedItem(){return this.which;}})}},
    NSMakeRect:(...a)=>a
});
const ui={
    displayDialog(message,o){assert.fail("Unexpected modal after save or during normal export: "+message);},
    chooseFileName(o){assert.equal(o.defaultName,names[exportCount]);return "/Users/test/Desktop/"+names[exportCount++];},
    doShellScript(cmd){
        const args=Array.from(cmd.matchAll(/'([^']*)'/g),a=>a[1]);
        if(args[0]==="/usr/bin/mktemp") return "/tmp/mock"+(++seq);
        if(args[1]==="devices") return JSON.stringify([{bus:"usb0",address:1,serial:"123"}]);
        if(args.includes("metadata")) return JSON.stringify(entries);
        if(args.includes("download")){
            assert(args.includes("--expected-name=A02.d"));assert.equal(args[args.indexOf("--index")+1],"1");
            assert.equal(args[0],exe);
            assert.equal(args.includes("--for-csv"), exportCount!==3);
            assert.equal(args[args.indexOf("--format")+1],"json");
            assert(args.includes("--expected-samples=7681") && args.includes("--expected-interval=1000"));
            if(!failed){failed=true;throw Error("USB disconnected");}
            files.set(args[args.indexOf("--output")+1],JSON.stringify({metadata:selected,samples}));
            return "";
        }
        if(args[0].endsWith("recordings-ui")){
            const req=JSON.parse(files.get(args[1]));
            traces.push(req.heading);
            let action,index=0;
            if(req.heading==="Power-Z Meters") action=count===4?"Quit":"List Recordings";
            else{
                assert.equal(req.heading,"Saved Recordings");
                assert.deepEqual(req.presentation.formats,["Compatible CSV","Raw JSON"]);
                assert.equal(req.presentation.savedCSV,count===2?"/Users/test/Desktop/A02-converted.csv":"");
                assert.equal(req.presentation.records[1].duration,"2h 8m 0s");
                assert.equal(req.presentation.records[1].interval,"1 s");
                assert.equal(req.presentation.records[1].readings,"7,681");
                assert.equal(req.presentation.records[1].name,"A02.d");
                if(count)assert(req.detail.includes(req.presentation.status));
                assert.equal(req.rows.length,2);assert(req.rows[1].includes("A02.d"));assert(req.rows[1].endsWith("1 s"));
                if(count===1) assert.match(req.detail,/Export failed for A02.d.*USB disconnected/);
                if(count===2) assert.match(req.detail,/Saved 7,681 readings to A02-converted\.csv \(1 s per reading\)\./);
                if(count===3) assert.match(req.detail,/Saved 7,681 readings to A02-raw\.json\./);
                assert.equal(req.initial,count===0?0:1);
                index=1;action=count++<3?"Export…":"Back to Devices";
            }
            const format=process.env.INLINE && action==="Export…"? (exportCount===2?1:0):undefined;
            return JSON.stringify({action,index,format});
        }
        assert.fail("Unhandled shell: "+cmd);
    }
};
// Exercise both the native task bridge and the shell fallback.
if (!process.env.SHELL_FALLBACK) {
    let pumps=0;
    $.NSRunLoop={currentRunLoop:{runUntilDate(){pumps++;}}};
    $.NSDate={dateWithTimeIntervalSinceNow:v=>v};
    $.NSPipe={get pipe(){return {fileHandleForReading:{}};}};
    $.NSTask={alloc:{get init(){return {
        get launch(){
            const path=this.arguments.dataUsingEncoding().s[0];
            this.standardOutput.fileHandleForReading.readDataToEndOfFile=wrap(ui.doShellScript("'"+this.launchPath+"' '"+path+"'"));
            this.running=true;
        },
        get isRunning(){const was=this.running;this.running=false;return was;},
        terminationStatus:0
    };}}};
    process.on("exit",()=>assert.equal(pumps,6));
}
const code=fs.readFileSync('Native.js','utf8');
const scope=vm.createContext({ObjC:{import(){},unwrap:s=>s},Application:{currentApplication:()=>ui},$});
vm.runInContext(code,scope);
scope.run([exe]);
assert.equal(exportCount,3);
assert.deepEqual(traces,["Power-Z Meters","Saved Recordings","Saved Recordings","Saved Recordings","Saved Recordings","Power-Z Meters"]);
const csv=files.get("/Users/test/Desktop/"+names[0]).trim().split("\r\n");
assert.equal(csv.length,7682);
assert.equal(csv.at(-1).split(",").at(-1),"7680000");
assert.equal(csv.at(-1).split(",")[4],"21.333333");
assert.equal(JSON.parse(files.get("/Users/test/Desktop/"+names[2])).samples.length,7681);
console.log("Inline failure and retry verified. Two consecutive exports return to the full recordings list without a completion modal; CSV/Raw JSON contents verified.");
assert.throws(()=>scope.makeCsv({metadata:selected,samples:samples.slice(1)}),/incomplete/);
assert.throws(()=>scope.makeCsv({metadata:selected,samples:[samples[1],...samples.slice(1)]}),/out-of-order/);

assert.throws(()=>scope.makeCsv({metadata:{...selected,interval_ms:0},samples}),/valid interval/);
assert.equal(scope.makeCsv({metadata:{...selected,interval_ms:10000},samples}).trim().split(",").at(-1),"76800000");
