#!/bin/bash
# Numbers, units and warnings.  Needs node.
cd "$(dirname "$0")/.." && node -e '
const fs=require("fs"),assert=require("assert");eval(fs.readFileSync("plugin/Format.js","utf8").replace(".pragma library","")+";globalThis.F={bytes,rate,short,heat,duration,warnings}");
const w=(v,d)=>Number(v).toFixed(d||0), t={t:k=>({days:"%1 d %2 h",hours:"%1 h %2 min",minutes:"%1 min"})[k]};
String.prototype.arg=function(x){return this.replace(/%(\d)/,()=>x)};
assert.equal(F.bytes(0,w),"0 B");assert.equal(F.bytes(1023.9,w),"1.0 KB");assert.equal(F.bytes(1536,w),"1.5 KB");assert.equal(F.bytes(-5,w),"0 B");assert.equal(F.bytes(undefined,w),"0 B");
assert.equal(F.rate(125000,true,w),"1.0 Mbit/s");assert.equal(F.rate(2048,false,w),"2.0 KB/s");
for(const v of [0,1,999,1023*1024,1024*1024,999.6*1024,1e9,5e11]) assert(F.short(v,false,w).length<=4,v+" "+F.short(v,false,w));
assert.equal(F.heat(100,true,w),"212°");assert.equal(F.heat(null,false,w),"");
assert.equal(F.duration(90061,t,w),"1 d 1 h");assert.equal(F.duration(3660,t,w),"1 h 1 min");
const d=c=>({cpu:{use:c},memory:{use:0},sensors:{},disk:{use:0}}),h={};let n=0;
for(let i=0;i<60;i++) n+=Object.keys(F.warnings(d(95),{cpu:90},h,2)).length; assert.equal(n,1,"one warning, not many");
F.warnings(d(88),{cpu:90},h,2); for(let i=0;i<60;i++) n+=Object.keys(F.warnings(d(95),{cpu:90},h,2)).length; assert.equal(n,1,"88 is not over yet");
F.warnings(d(50),{cpu:90},h,2); for(let i=0;i<60;i++) n+=Object.keys(F.warnings(d(95),{cpu:90},h,2)).length; assert.equal(n,2,"again after a real fall");
assert.deepEqual(F.warnings(d(100),{},{},2),{});console.log("format: ok")'
