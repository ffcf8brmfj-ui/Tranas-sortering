'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {randomUUID}=require('node:crypto');
const {createShop,offer,KEY}=require('../reward-shop.js');
const id=()=>randomUUID(),uid=id(),parent=id(),other=id(),pid=id(),rid=id(),foreign=id();
let user=uid,role='child',price=3,active=true,title='Glass',balance=10,reserved=0,spent=0,requests=[],keys=new Map(),storageMap=new Map(),calls=[],network=true,lost=false,storageFail=false,inspectFail=false,testMode=false;
const storage={getItem:k=>storageMap.get(k)||null,setItem:(k,v)=>{if(storageFail)throw Error('Storage unavailable');storageMap.set(k,v)},removeItem:k=>storageMap.delete(k)};
function inspect(){if(inspectFail)throw Error('Network failed');return Promise.resolve(structuredClone({uid:user,role,snapshot:{test_mode:testMode,profiles:[{id:pid,available:balance,reserved,spent}],rewards:active||role==='parent'?[{id:rid,title,price,active}]:[],requests}}))}
const ok=data=>({data});const err=(message)=>({error:{message}});
const client={rpc:async(name,a)=>{calls.push({name,a});switch(name){
case 'aa_shop_request':{assert.equal(role,'child');if(keys.has(a.p_key))return ok(keys.get(a.p_key));if(a.p_reward!==rid||!active)return err('Reward unavailable');if(a.p_price!==price||a.p_title!==title)return err('Offer changed');if(balance<price)return err('Insufficient available stars');const req={id:id(),profile_id:pid,status:'pending',title,price};requests.push(req);keys.set(a.p_key,req.id);balance-=price;reserved+=price;if(lost){lost=false;throw Error('Network lost after commit')}return ok(req.id)}
case 'aa_set_reward':assert.equal(role,'parent');if(a.p_user_reward!==null)assert.equal(a.p_user_reward,rid);price=a.p_price;title=a.p_title;active=a.p_active;return ok(rid);
case 'aa_decide_reward':{assert.equal(role,'parent');const r=requests.find(r=>r.id===a.p_request);assert.equal(r.status,'pending');r.status=a.p_approve?'approved':'rejected';reserved-=r.price;if(a.p_approve)spent+=r.price;else balance+=r.price;return ok(r.status)}
case 'aa_parent_history':assert.equal(role,'parent');return ok(requests.slice(a.p_offset));
default:throw Error('Unexpected '+name)}}};
const make=()=>createShop({client,inspect,storage,uuid:id,online:()=>network});
(async()=>{
 let n=0,s=make();const check=()=>n++;let state=await inspect(),r=state.snapshot.rewards[0];
 assert.throws(()=>offer('',3));assert.throws(()=>offer('x',1.5));assert.throws(()=>offer('x',0));assert.throws(()=>offer('x',1000001));assert.deepEqual(offer(' x ','5'),{title:'x',price:5});check();
 network=false;await assert.rejects(s.request(state,r),/internet/);assert.equal(calls.length,0);network=true;check();
 storageFail=true;await assert.rejects(s.request(state,r),/Storage/);assert.equal(calls.length,0);storageFail=false;check();
 await assert.rejects(s.request(state,{...r,id:foreign}),/ändrats/);assert.equal(calls.length,0);check();
 price=4;await assert.rejects(s.request(state,r),/ändrats/);assert.equal(calls.length,0);price=3;check();
 lost=true;await assert.rejects(s.request(state,r),/Network lost/);assert.equal(balance,7);assert.equal(reserved,3);assert.equal(requests.length,1);const pending=s.pending(state);assert(pending);check();
 s=make();await assert.rejects(s.request(state,r),/tidigare/);assert.equal(requests.length,1);check();
 user=other;await assert.rejects(s.request(state,null),/ändrats/);assert.equal(s.pending(await inspect()),null);user=uid;check();
 active=false;state=await s.request(state,null);assert.equal(balance,7);assert.equal(requests.length,1);assert.equal(s.pending(state),null);assert.equal(calls[0].a.p_key,calls[1].a.p_key);active=true;check();
 r=(await inspect()).snapshot.rewards[0];const a=s.request(state,r),b=s.request(state,r);await assert.rejects(b,/pågår/);state=await a;assert.equal(requests.length,2);assert.equal(balance,4);check();
 await assert.rejects(s.save(state,{title:'x',price:1,active:true}),/behörighet/);await assert.rejects(s.decide(state,requests[0].id,true),/behörighet/);await assert.rejects(s.history(state),/behörighet/);check();
 role='parent';user=parent;let ps=await inspect();await assert.rejects(s.request(ps,r),/behörighet/);check();
 await assert.rejects(s.save(ps,{id:foreign,title:'x',price:1,active:true}),/hör inte/);check();
 await assert.rejects(s.save(ps,{id:rid,title:'x',price:1,active:true,original:{...r,price:8}}),/ändrats/);check();
 ps=await s.save(ps,{id:rid,title:'Ny glass',price:6,active:false,original:r});assert.equal(ps.snapshot.rewards[0].title,'Ny glass');assert.equal(ps.snapshot.rewards[0].active,false);check();
 ps=await s.decide(ps,requests[0].id,true);assert.equal(spent,3);assert.equal(reserved,3);check();
 ps=await s.decide(ps,requests[1].id,false);assert.equal(balance,7);assert.equal(reserved,0);check();
 await assert.rejects(s.decide(ps,requests[1].id,false),/redan/);check();
 const h=await s.history(ps,0);assert.equal(h.rows.length,2);await assert.rejects(s.history(ps,-1),/Ogiltig/);check();
 testMode=true;await assert.rejects(s.save(ps,{id:rid,title:'x',price:1,active:true}),/behörighet/);testMode=false;check();
 inspectFail=true;const c=calls.length;await assert.rejects(s.save(ps,{id:rid,title:'x',price:1,active:true}),/Network/);assert.equal(calls.length,c);inspectFail=false;check();
 assert.equal([...storageMap.keys()].filter(k=>k.startsWith(KEY)).length,0);assert.equal(balance+reserved+spent,10);check();
 const app=path.join(__dirname,'..'),html=fs.readFileSync(path.join(app,'spargris-konto.html'),'utf8'),index=fs.readFileSync(path.join(app,'index.html'),'utf8'),sw=fs.readFileSync(path.join(app,'sw.js'),'utf8');
 for(const id of ['parent-shop','parent-pending','parent-rewards','history-rows','child-rewards','child-requests','child-retry','refresh-shop'])assert(html.includes('id="'+id+'"'));
 assert(html.includes('reward-shop.js?rev=2.39'));assert(index.includes('Version 2.47.1'));assert(sw.includes('aventyrsakademin-v73'));assert(sw.includes('rev=2.46'));assert(sw.includes('reward-shop.js?rev=2.39'));assert(!html.includes('sb_secret_'));check();
 console.log('Reward shop regression: '+n+' passed');
})().catch(e=>{console.error(e);process.exitCode=1});
