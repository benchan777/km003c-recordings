const assert=require("node:assert/strict"), fs=require("node:fs"),vm=require("node:vm");
const code=fs.readFileSync(__dirname+"/Native.js","utf8");
const device={bus:"1",address:7,serial:"A'B"},item={filename:"A04.d",interval_ms:1000,sample_count:4376,final_charge_uah:0,final_energy_uwh:0};
const samples=Array.from({length:4376},(_,index)=>({index,voltage_uv:10000000,current_ua:1000000,charge_uah:0,energy_uwh:0}));
const job={kind:"export",index:1,device,item,csv:true};
function test(options={}){
    const calls=[],stages=[],files=[],graphs=[],questions=[];
    let delays=0,attempt=0;
    const log=JSON.stringify({metadata:options.item||item,samples:options.samples||samples});
    const c=vm.createContext({
        kmStage:(phase,n,t)=>{stages.push([phase,n,t]);return !options.cancel||n<512;},
        kmRun:args=>{
            calls.push(Array.from(args));
            if(args.includes("metadata"))return {output:JSON.stringify(options.fresh)};
            const error=options.errors?.[attempt++];
            return error?{error}:{output:log};
        },
        kmDelay:()=>delays++,kmConfirm:m=>{questions.push(m);return !!options.approve;},
        kmGraph:data=>{if(options.graphError)return "Invalid graph";graphs.push(data);return "";},
        kmSave:data=>{if(options.exists)return "File exists";files.push(data);return "";}
    });
    vm.runInContext(code,c);
    const result=JSON.parse(c.performJob(JSON.stringify({...job,...options.job})));
    return {calls,stages,files,graphs,questions,delays,log,result};
}
const good=test();
assert.equal(good.result.count,4376);
assert.deepEqual(good.calls[0],["--usb-bus=1","--usb-address=7","--usb-serial=A'B","download","--progress",
    "--block-reads","--for-csv","--index","1","--format","json","--expected-name=A04.d","--expected-samples=4376","--expected-interval=1000"]);
const rows=good.files[0].trim().split("\r\n");
assert.equal(rows.length,4377);
assert.equal(rows[1],"10,1,10,10,0.000000,0.000000,0");
assert.equal(rows.at(-1),"10,1,10,10,0.000000,0.000000,4375000");
assert.deepEqual(good.stages.at(-1),["Converting to CSV",4376,4376]);
assert.equal(good.stages.filter(([s])=>s==="Converting to CSV").length,19);
const raw=test({job:{csv:false}});
assert(!raw.calls[0].includes("--for-csv"));assert.equal(raw.files[0],raw.log);
assert(raw.calls[0].includes("--review-counters"));assert.equal(raw.questions.length,0);
const negative={index:0,voltage_uv:11966000,current_ua:-216000,charge_uah:-1721211,energy_uwh:-20405210};
const differing={filename:"A06.d",interval_ms:1000,sample_count:1,final_charge_uah:-1721221,final_energy_uwh:-20405332};
const mismatch={job:{csv:false,item:differing},item:differing,samples:[negative]};
const unchanged=test(mismatch);
assert.equal(unchanged.calls.length,1);assert.equal(unchanged.questions.length,0);
assert.equal(unchanged.files[0],unchanged.log);
const negCsv=test({...mismatch,job:{csv:true,item:differing}});
assert.equal(negCsv.questions.length,0);
assert.equal(negCsv.files[0].trim().split("\r\n").at(-1),"11.966,0.216,2.58466,55.3981,20.405210,1.721211,0");
// A summary cannot change a stored sample or prevent a raw download.
for (const changes of [
    {final_energy_uwh:null,final_charge_uah:undefined},
    {final_charge_uah:2147483648},
    {final_energy_uwh:1.5,final_charge_uah:0},
    {final_energy_uwh:-2147483648,final_charge_uah:2147483647}
]) {
    const options={...mismatch,item:{...differing,...changes}};
    assert.equal(test({...options,job:{item:differing,csv:true}}).files[0],negCsv.files[0]);
    const rawResult=test(options);
    assert.equal(rawResult.files[0],rawResult.log);
    assert.equal(rawResult.questions.length,0);
}
const mixedItem={...item,sample_count:4};
const mixed={item:mixedItem,job:{item:mixedItem},samples:[0,-2,1,1].map((a,index)=>({
    index,voltage_uv:9000000,current_ua:a*1000000,
    energy_uwh:[-5671,-11247,456,700][index],charge_uah:[-478,-949,123,567][index]
}))};
const mixedCsv=test(mixed).files[0];
assert.deepEqual(mixedCsv.trim().split("\r\n").slice(1),[
    "9,0,0,0,0.005671,0.000478,0",
    "9,2,18,4.5,0.011247,0.000949,1000",
    "9,1,9,9,0.022950,0.002021,2000",
    "9,1,9,9,0.023194,0.002465,3000"
]);
assert.equal(test({...mixed,job:{item:mixedItem,kind:"graph"}}).graphs[0],mixedCsv);
for(const bad of [{energy_uwh:undefined},{charge_uah:"5"},{energy_uwh:2147483648}]) {
    const r=test({...mixed,samples:[{...mixed.samples[0],...bad},...mixed.samples.slice(1)]});
    assert.match(r.result.error,/counter/);
    assert.equal(r.files.length,0);
}
for(const changes of [{samples:[]},{samples:[{...negative,index:1}]},
    {samples:[{...negative,current_ua:null}]},{errors:["Invalid packet"]}]){
    const r=test({...mismatch,...changes});
    assert(r.result.error);assert(!r.files.length);assert(!r.questions.length);
}
console.log("Signed JSON totals, sample-only totals, cancellation and positive CSV passed.");
for(const opts of [{samples:samples.slice(1)},{samples:[...samples].reverse()},{item:{...item,filename:"B.d"}},
    {cancel:true},{exists:true},{errors:["KM_TIMEOUT|timed out","KM_TIMEOUT|timed out"]},{errors:["bad packet"]}]){
    const r=test(opts);assert(r.result.error);assert.equal(r.files.length,0);
}
const retry=test({errors:["KM_TIMEOUT|USB timed out"]});
assert.equal(retry.delays,1);assert.equal(retry.files.length,1);
assert.deepEqual(retry.files,good.files);
for(const job of [{csv:true},{csv:false},{kind:"graph"}]){
    for(const error of ["KM_TIMEOUT|Timeout during USB operation: deadline has elapsed","KM_REFUSED|MemoryRead at 0x98000120 was rejected"]){
        const r=test({job,errors:[error]});
        assert.equal(r.calls.length,2);
        assert(r.calls[0].includes("--block-reads"));
        assert.deepEqual(r.calls[1],r.calls[0].filter(x=>x!=="--block-reads"));
        assert.deepEqual(r.files,job.kind?[]:job.csv?good.files:raw.files);
        assert.deepEqual(r.graphs,job.kind?good.files:[]);
    }
}
assert.equal(test({errors:["Invalid packet"]}).calls.length,1);
assert.equal(test({errors:["Invalid packet: timeout in filename"]}).calls.length,1);
const exhausted=test({errors:["KM_TIMEOUT|First","KM_TIMEOUT|Second"]});
assert.equal(exhausted.calls.length,2);
assert.equal(exhausted.result.error,"Second");
const next={...item,interval_ms:5000};
const changed={errors:["KM_STALE|The selected recording changed."],fresh:[next],item:next};
const reject=test(changed);assert.equal(reject.questions.length,1);assert(reject.result.cancelled);assert(!reject.files.length);
const confirm=test({...changed,approve:true});
assert.equal(confirm.result.index,0);assert.equal(confirm.result.records[0].interval,"5 s");
assert.deepEqual(confirm.result.summary,{recordings:"1",readings:"4,376",size:"70.02 KB"});
assert.equal(confirm.files[0].trim().split(",").at(-1),"21875000");
assert.equal(test({...changed,fresh:[next,next],approve:true}).files.length,0);
assert.equal(test({...changed,item,fresh:[item]}).files.length,1);
console.log("CSV, raw JSON, progress, interval, validation, retry, selection changes, cancellation and save errors passed.");
// Direct viewing always uses compatible CSV, even when Raw JSON is selected
// for the next export. There should be no second download or file write.
const view={kind:"graph",csv:false};
const direct=test({job:view});
assert.equal(direct.result.count,4376);
assert.deepEqual(direct.calls,good.calls);
assert.deepEqual(direct.stages,good.stages);
assert.deepEqual(direct.files,[]);
assert.deepEqual(direct.graphs,good.files);
const retryView=test({job:view,errors:["KM_TIMEOUT|USB timeout"]});
assert.equal(retryView.calls.length,2);
assert.deepEqual(retryView.files,[]);
assert.deepEqual(retryView.graphs,good.files);
const stale=test({...changed,job:view,approve:true});
assert.equal(stale.result.index,0);assert.equal(stale.questions.length,1);
assert.match(stale.questions[0],/View the updated recording/);
assert.deepEqual(stale.graphs,confirm.files);
assert.deepEqual(stale.files,[]);
for(const opts of [changed,{cancel:true},{samples:samples.slice(1)},{errors:["bad packet"]},
    {graphError:true},{job:{item:{...item,interval_ms:0}}}]){
    const r=test({...opts,job:{...view,...opts.job}});
    assert(r.result.error || r.result.cancelled);
    assert(!r.files.length && !r.graphs.length);
}
console.log("Graph opens from one simulated download, matches CSV byte-for-byte, and handles retry, catalog changes, cancellation and invalid data.");

// Same signed capture, two interruptions. Raw Graph must never invoke
// makeCsv, substitute a summary, prompt to save JSON, or issue another read.
{
    const values=[0,1000000,2000000,0,100000,200000,1000,10000];
    const metadata={...item,sample_count:values.length,final_energy_uwh:-10100,final_charge_uah:-101};
    const log={metadata,samples:values.map((wh,index)=>({
        index, voltage_uv:12345678,current_ua:-123456,charge_uah:-100,energy_uwh:-wh
    }))};
    const original=JSON.stringify(log);
    let reads=0, conversions=0, rawGraph, preview, saved;
    const c=vm.createContext({
        kmStage:()=>true,kmRun:args=>{reads++;return {output:original};},
        kmConfirm:()=>{throw Error("Unexpected prompt");},
        kmRawGraph:(text,indices)=>{rawGraph=text;assert.deepEqual([...indices],[3,6]);return "";},
        kmGraph:(text,indices,source)=>{assert.equal(source,original);preview=text;assert.deepEqual([...indices],[3,6]);return "";},
        kmSave:text=>{saved=text;return "";}
    });
    vm.runInContext(code,c);
    const convert=c.makeCsv;
    c.makeCsv=(...args)=>{conversions++;return convert(...args);};
    const perform=opts=>{
        const out=JSON.parse(c.performJob(JSON.stringify({...job,item:metadata,...opts})));
        assert(!out.error,out.error);
    };
    perform({kind:"graph",rawGraph:true});
    assert.equal(rawGraph,original);assert.equal(conversions,0);assert.equal(reads,1);
    perform({kind:"saveGraphCSV",rawLog:rawGraph});
    assert.equal(reads,1);assert.equal(conversions,1);
    const fromRaw=saved;
    perform({kind:"compareGraph",rawLog:original});
    assert.equal(preview,saved);
    rawGraph=null;
    perform({kind:"compareGraph",rawGraph:true,rawLog:original});
    assert.equal(rawGraph,original);assert.equal(reads,1);assert.equal(conversions,2);
    perform({kind:"graph"});
    perform({kind:"export"});
    assert.equal(saved,fromRaw);assert.equal(saved,preview);
    assert.deepEqual(saved.trim().split("\r\n").slice(1).map(row=>row.split(",")[4]),
        ["0.000000","1.000000","2.000000","2.000000","2.100000","2.200000","2.201000","2.210000"]);
    assert.equal(saved.trim().split(",").at(-2),"0.000100");
    log.metadata.final_charge_uah=-500000;
    log.metadata.final_energy_uwh=-2210100;
    assert.equal(convert(log),saved);
    for(const curve of [[100,90,110],[100,0,101],[100,0,1,102],[100,200,0],[100,80,0,5]]){
        assert.equal(c.counterTrack(curve).events.length,0);
    }
    console.log("Raw graph bypass, lazy save, multiple Wh resets, summary handling and dip rejection passed.");
}
{
    const c=vm.createContext({});
    vm.runInContext(code,c);
    const track=c.counterTrack([-1847388,-1851643,1455571,1456996,1458387,1458177,1457977]);
    assert.deepEqual([...track.events],[2,5]);
    assert.deepEqual([...track.values],[1847388,1851643,1851643,1853068,1854459,1854669,1854869]);
    assert.deepEqual([...c.counterTrack([6730,2840,-1372,-5266]).values],[6730,10620,14832,18726]);
    assert.deepEqual([...c.counterTrack([100,0,1,102]).values],[100,100,100,102]);
    console.log("Signed reversals, zero crossings, brief dropouts and counter jumps passed.");
}
{
    const c=vm.createContext({});
    vm.runInContext(code,c);
    for(const sign of [-1,1]){
        const track=c.counterTrack([1000,0,0,0,1050,1060].map(x=>sign*x));
        assert.deepEqual([...track.values],[1000,1000,1000,1000,1050,1060]);
        assert.deepEqual([...track.uncertain],[1]);
        assert.deepEqual([...track.events],[1]);
    }
    assert.deepEqual([...c.counterTrack([1000,0,0,0,1051]).uncertain],[]);
    assert.deepEqual([...c.counterTrack([1000,0,0,0,10,20]).values],[1000,1000,1000,1000,1010,1020]);
    assert.deepEqual([...c.counterTrack([1000,1001,-500,-501]).uncertain],[2]);
}
