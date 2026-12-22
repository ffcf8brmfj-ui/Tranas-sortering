'use strict';
const assert=require('node:assert/strict');const {createSync,initial,receipt,normalize,valid,PREFIX}=require('../league.js');
const copy=v=>JSON.parse(JSON.stringify(v));
(async()=>{
 let member={id:'a',name:'A'},rev=0,remote={},board=[],online=true,failAfterSave=false,conflicts=0,calls=0;
 let rpc=async(action,p)=>{if(!online)throw Error('offline');calls++;if(action==='save'){if(JSON.stringify(p.state)!==JSON.stringify(remote)){if(p.revision!==rev)return {conflict:true};remote=copy(p.state);rev++;}if(failAfterSave){failAfterSave=false;throw Error('response lost')}}return {member,revision:rev,state:copy(remote),board}};
 const map=new Map(),storage={getItem:k=>map.get(k)||null,setItem:(k,v)=>{assert(k.startsWith(PREFIX));map.set(k,v)}};
 const make=()=>createSync({storage,rpc,onConflict:()=>conflicts++,timer:()=>1,cancel:()=>{}});
 let a=make(),state=a.open(await rpc('snapshot',{}));state.profiles.adult.stars=3;a.stage(state);assert(await a.flush());assert.equal(remote.profiles.adult.stars,3);assert.equal(rev,1);
 let b=make();assert.equal(b.open(await rpc('snapshot',{})).profiles.adult.stars,3);
 online=false;state.profiles.adult.stars=4;a.stage(state);assert.equal(await a.flush(),false);assert.equal(a.isDirty(),true);online=true;
 let c=make();assert.equal(c.open(await rpc('snapshot',{})).profiles.adult.stars,4);assert(await c.flush());assert.equal(rev,2);
 state.profiles.adult.stars=5;c.stage(state);failAfterSave=true;assert.equal(await c.flush(),false);assert.equal(rev,3);assert(await c.flush());assert.equal(rev,3);
 const other=initial();other.profiles.adult.stars=8;b.stage(other);assert.equal(await b.flush(),false);assert(b.isConflict());assert.equal(remote.profiles.adult.stars,5);assert.equal(conflicts,1);const restored=await b.useServer();assert.equal(restored.state.profiles.adult.stars,5);assert(map.has(PREFIX+'a:backup'));
 member={id:'b',name:'B'};rev=0;remote={};let d=make();assert.equal(d.open(await rpc('snapshot',{})).profiles.adult.stars,0);assert(map.has(PREFIX+'a'));assert(map.has(PREFIX+'b'));
 assert(valid(normalize('ABCDEF00-12345678-ABCDEF00-12345678')));assert(!valid('123'));
 const a6=Array.from({length:6},(_,i)=>({id:String(i),selected:'x'})), x=initial();receipt(x,'level',a6);receipt(x,'level',a6);assert.equal(x.leagueReceipts.length,1);assert.throws(()=>receipt(x,'other',[]));
 console.log('League sync – isolation, resume, lost response, conflict, backup, receipts passed; RPCs:',calls);
})().catch(e=>{console.error(e);process.exitCode=1});
