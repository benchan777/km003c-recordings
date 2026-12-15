const assert=require("node:assert/strict"), fs=require("node:fs"),vm=require("node:vm");
const code=fs.readFileSync(__dirname+"/Native.js","utf8");
const device={bus:"1",address:7,serial:"A'B"},item={filename:"A04.d",interval_ms:1000,sample_count:4376};
const samples=Array.from({length:4376},(_,index)=>({index,voltage_uv:10000000,current_ua:1000000,charge_uah:0,energy_uwh:0}));
const job={kind:"export",index:1,device,item,csv:true};
function test(options={}){
    const calls=[],stages=[],files=[],questions=[];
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
        kmSave:data=>{if(options.exists)return "File exists";files.push(data);return "";}
    });
    vm.runInContext(code,c);
    const result=JSON.parse(c.performJob(JSON.stringify({...job,...options.job})));
    return {calls,stages,files,questions,delays,log,result};
}
const good=test();
assert.equal(good.result.count,4376);
assert.deepEqual(good.calls[0],["--usb-bus=1","--usb-address=7","--usb-serial=A'B","download","--progress",
    "--for-csv","--index","1","--format","json","--expected-name=A04.d","--expected-samples=4376","--expected-interval=1000"]);
const rows=good.files[0].trim().split("\r\n");
assert.equal(rows.length,4377);
assert.equal(rows[1],"10,1,10,10,0.000000,0.000000,0");
assert.equal(rows.at(-1),"10,1,10,10,12.152778,1.215278,4375000");
assert.deepEqual(good.stages.at(-1),["Converting to CSV",4376,4376]);
assert.equal(good.stages.filter(([s])=>s==="Converting to CSV").length,19);
const raw=test({job:{csv:false}});
assert(!raw.calls[0].includes("--for-csv"));assert.equal(raw.files[0],raw.log);
for(const opts of [{samples:samples.slice(1)},{samples:[...samples].reverse()},{item:{...item,filename:"B.d"}},
    {cancel:true},{exists:true},{errors:["timed out","timed out"]},{errors:["bad packet"]}]){
    const r=test(opts);assert(r.result.error);assert.equal(r.files.length,0);
}
const retry=test({errors:["USB timed out"]});
assert.equal(retry.delays,1);assert.equal(retry.files.length,1);
const next={...item,interval_ms:5000};
const changed={errors:["The selected recording changed."],fresh:[next],item:next};
const reject=test(changed);assert.equal(reject.questions.length,1);assert(reject.result.cancelled);assert(!reject.files.length);
const confirm=test({...changed,approve:true});
assert.equal(confirm.result.index,0);assert.equal(confirm.result.records[0].interval,"5 s");
assert.equal(confirm.files[0].trim().split(",").at(-1),"21875000");
assert.equal(test({...changed,fresh:[next,next],approve:true}).files.length,0);
assert.equal(test({...changed,item,fresh:[item]}).files.length,1);
console.log("CSV, raw JSON, progress, interval, validation, retry, selection changes, cancellation and save errors passed.");
