'use strict';
const assert=require('node:assert/strict');const {createSync,initial,receipt,normalize,valid,PREFIX}=require('../league.js');
const copy=v=>JSON.parse(JSON.stringify(v));
async function testRegistration(){
 const {mount}=require('../league.js'),{createHash,webcrypto}=require('node:crypto');
 if(!globalThis.crypto)globalThis.crypto=webcrypto;
 const secret='0123456789abcdef0123456789abcdef';
 const sha=s=>createHash('sha256').update(s).digest('hex');
 async function scenario(action,{invalid=false,existing=false}={}){
  const elements=new Map(),storageMap=new Map(),requests=[],calls=[],buttons=[];
  const el=id=>{if(!elements.has(id))elements.set(id,{value:'',classList:{add(){},remove(){},toggle(){}},textContent:'',innerHTML:''});return elements.get(id)};
  const document={getElementById:el,querySelectorAll:()=>buttons};
  const user={id:'synthetic-adult',is_anonymous:true};let session=existing?{user}:null;
  const auth={getSession:async()=>({data:{session}}),getUser:async()=>({data:{user}}),signInAnonymously:async opts=>{requests.push(opts);session={user};return {data:{session}}}};
  const member={id:'synthetic-member',name:'Testspelare',avatar:'👑',owner:action==='create'};
  const snapshot={member,group:'Mästarnas testliga',revision:0,state:{},board:[]};
  const sdk={createClient:()=>({auth,rpc:async (name,{p_action,p_payload})=>{assert.equal(name,'aa_league');calls.push([p_action,p_payload]);return {data:p_action==='snapshot'?{member:null}:snapshot}}})};
  mount({loadSdk:async()=>sdk,start:()=>{},storage:{getItem:k=>storageMap.get(k)||null,setItem:(k,v)=>storageMap.set(k,v)},document,window:{addEventListener(){},setInterval(){}}});
  await new Promise(r=>setImmediate(r));
  el('leaguePlayer').value=invalid?'':'Mathias';el('leagueAvatar').value='👑';el('leagueGroup').value='Mästarnas testliga';el('leagueJoin').value=invalid?'invalid':secret;el('leaguePersonal').value=invalid?'invalid':secret;
  await el(({create:'leagueCreate',join:'leagueJoinBtn',connect:'leagueConnect'})[action]).onclick();
  if(invalid){assert.equal(requests.length,0);assert.equal(calls.filter(([a])=>a!== 'snapshot').length,0);return}
  assert.equal(requests.length,existing?0:1);
  if(!existing){assert.deepEqual(requests[0],{options:{data:action==='create'?{aa_league_signup:'create'}:{aa_league_signup:action,aa_league_code_hash:sha(secret)}}});assert(!JSON.stringify(requests).includes(secret))}
  const [submitted,payload]=calls.at(-1);assert.equal(submitted,action);
  if(action==='join')assert.equal(payload.invite,secret);if(action==='connect')assert.equal(payload.secret,secret);
  assert.notEqual(el('leagueCodeSecret').textContent,'');assert.equal(el('leagueName').textContent,'Mästarnas testliga · 👑 Testspelare');
 }
 for(const action of ['create','join','connect']){await scenario(action);await scenario(action,{invalid:true});await scenario(action,{existing:true})}
 console.log('League registration – create, join, connect, valid/invalid forms, existing sessions, no raw code in signup metadata: 9 cases passed');
}

(async()=>{
 await testRegistration();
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
