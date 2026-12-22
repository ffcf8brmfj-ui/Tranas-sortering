'use strict';
// Simulated DOM and SDK; verifies real event handlers without production accounts.
const assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs'),path=require('node:path');
const {randomUUID}=require('node:crypto');
const html=fs.readFileSync(path.join(__dirname,'..','spargris-konto.html'),'utf8'),core=html.match(/<script id="wallet-auth-core">([\s\S]*?)<\/script>/)[1],ui=html.match(/<script id="wallet-auth-ui">([\s\S]*?)<\/script>/)[1],shop=fs.readFileSync(path.join(__dirname,'..','reward-shop.js'),'utf8');
class El{constructor(){this.childNodes=[];this.handlers={};this.hidden=false;this.disabled=false;this.isConnected=true;this.value='';this.checked=false;this.textContent=''}append(...els){this.childNodes.push(...els)}replaceChildren(){this.childNodes=[]}addEventListener(e,fn){this.handlers[e]=fn}focus(){}fire(e){this.handlers[e]?.({preventDefault(){}})}}
const tick=async()=>{for(let i=0;i<30;i++)await new Promise(r=>setImmediate(r))};
function mock(role){
 const els=Object.fromEntries([...html.matchAll(/id="([^"]+)"/g)].map(m=>[m[1],new El()]));const windowEvents={},storageMap=new Map();
 const uid=randomUUID(),pid=randomUUID(),rid=randomUUID(),qid=randomUUID();let sharing=false;let rewards=[{id:rid,title:'Glass',price:3,active:true}],requests=role==='parent'?[{id:qid,profile_id:pid,title:'Glass',price:3,status:'pending',created_at:new Date().toISOString()}]:[],available=role==='parent'?2:5,reserved=role==='parent'?3:0,spent=0;
 const user={id:uid,is_anonymous:role==='child'},ok=data=>({data});
 function snap(){return structuredClone({role,test_mode:false,profiles:[{id:pid,label:'Upptäckaren',grade:5,available,earned:5,reserved,spent}],rewards:role==='parent'?rewards:rewards.filter(r=>r.active),requests,devices:[]})}
 const client={auth:{getSession:async()=>ok({session:{user}}),getUser:async()=>ok({user})},rpc:async(name,a)=>{switch(name){case 'aa_wallet_snapshot':return ok(snap());case 'aa_learning_parent':assert.equal(role,'parent');return ok({enabled:sharing,reports:[]});case 'aa_learning_share':assert.equal(role,'parent');sharing=a.p_enabled;return ok(null);case 'aa_set_reward':{let r=rewards.find(x=>x.id===a.p_user_reward);if(!r){r={id:randomUUID()};rewards.push(r)}Object.assign(r,{title:a.p_title,price:a.p_price,active:a.p_active});return ok(r.id)}case 'aa_shop_request':available-=a.p_price;reserved+=a.p_price;requests.push({id:qid,profile_id:pid,title:a.p_title,price:a.p_price,status:'pending',created_at:new Date().toISOString()});return ok(qid);case 'aa_decide_reward':requests[0].status=a.p_approve?'approved':'rejected';reserved=0;if(a.p_approve)spent=3;else available+=3;return ok(requests[0].status);case 'aa_parent_history':return ok([{id:qid,profile_id:pid,kind:'approve',amount:3,title:'Glass',created_at:new Date().toISOString()}]);default:throw Error(name)}}};
 const env={document:{getElementById:id=>{assert(els[id],id);return els[id]},createElement:()=>new El(),querySelectorAll:()=>Object.values(els),addEventListener(){},hidden:false},navigator:{onLine:true},localStorage:{getItem:k=>storageMap.get(k)||null,setItem:(k,v)=>storageMap.set(k,v),removeItem:k=>storageMap.delete(k)},crypto:{randomUUID},confirm:()=>true,supabase:{createClient:()=>client},addEventListener:(e,fn)=>windowEvents[e]=fn,setInterval(){},console};env.window=env;env.AALearningOverview=require('../learning-overview');
 vm.createContext(env);for(const script of [core,shop,ui])vm.runInContext(script,env);
 return {els,env,windowEvents}
}
const descendants=e=>[e,...e.childNodes.flatMap(descendants)],find=(e,t)=>descendants(e).find(x=>x.textContent===t);
(async()=>{
 let {els,env,windowEvents}=mock('parent');await tick();assert(!els['parent-shop'].hidden);assert(els.child.hidden);assert(!els['learning-parent'].hidden);assert.equal(els['learning-toggle'].textContent,'Aktivera delning');els['learning-toggle'].fire('click');await tick();assert.equal(els['learning-toggle'].textContent,'Stäng av och radera delade sammanfattningar');assert(els['learning-results'].childNodes.length===1);els['learning-toggle'].fire('click');await tick();assert.equal(els['learning-results'].childNodes.length,0);
 els['reward-title'].value='Biobesök';els['reward-price'].value='8';els['reward-active'].checked=true;els['reward-form'].fire('submit');await tick();assert(find(els['parent-rewards'],'Biobesök'));assert.equal(els.notice.textContent,'Belöningen är sparad.');
 find(els['parent-pending'],'Godkänn').fire('click');await tick();assert(find(els['parent-decided'],'Godkänd'));assert(find(els['parent-balances'],'⭐ 2 tillgängliga'));
 els['history-load'].fire('click');await tick();assert(find(els['history-rows'],'Upptäckaren · Förbrukade'));
 ({els,env,windowEvents}=mock('child'));await tick();assert(!els.child.hidden);assert(els['parent-shop'].hidden);assert(els['learning-parent'].hidden);
 find(els['child-rewards'],'Önska belöningen').fire('click');await tick();assert(find(els['child-requests'],'Väntar på svar'));assert(find(els['child-rewards'],'Behöver 1 stjärnor till').disabled);
 env.navigator.onLine=false;windowEvents.offline();assert(els.child.hidden);assert(!els['retry-connection'].hidden);
 env.navigator.onLine=true;windowEvents.online();await tick();assert(!els.child.hidden);assert(find(els['child-requests'],'Väntar på svar'));
 console.log('Reward shop UI simulated parent/child flows passed');
})().catch(e=>{console.error(e);process.exitCode=1});
