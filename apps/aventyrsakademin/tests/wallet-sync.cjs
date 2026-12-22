const assert=require('node:assert/strict');
const {createWalletSync,AUTH,STATE,REVISION}=require('../wallet-sync.js');
const uid='11111111-1111-4111-8111-111111111111',uid2='22222222-2222-4222-8222-222222222222',pid='33333333-3333-4333-8333-333333333333',pid2='44444444-4444-4444-8444-444444444444';
const parent='55555555-5555-4555-8555-555555555555';
const map=new Map(),storage={getItem:k=>map.get(k)||null,setItem:(k,v)=>map.set(k,v)};
const ok=data=>({data,error:null}),err=(code,message)=>({data:null,error:{code,message}});
let user={id:uid,is_anonymous:true},network=true,unpaired=false,lostResponse=false,invalid=false,pass=true,failSnapshot=false,serverCredits=new Set(),calls=[],sdkCalls=0,amount=0;
function session(u){user=u;if(u)storage.setItem(AUTH,JSON.stringify({user:u}));else map.delete(AUTH)}
function profile(id=pid,key='11',grade=5){return {id,local_key:key,grade,label:'Elev',earned:amount,available:amount,reserved:0,spent:0}}
const client={auth:{getSession:async()=>ok({session:user?{user}:null}),getUser:async()=>ok({user})},rpc:async(name,args)=>{
 if(name==='aa_wallet_snapshot'){if(failSnapshot)throw Error('network');if(unpaired)return err('42501','Device not paired');return ok(user.is_anonymous?{role:'child',profiles:[user.id===uid?profile():profile(pid2,'9',3)]}:{role:'parent',profiles:[profile(),profile(pid2,'9',3)]})}
 assert.equal(name,'aa_claim_diagnostic');calls.push({uid:user.id,args});
 if(invalid)return err('22023','Invalid or duplicate question/answer');if(!pass)return ok({status:'not_passed',correct:3,stars:0});
 const key=user.id+'|'+args.p_subject+'|'+args.p_checkpoint;
 if(serverCredits.has(key))return ok({status:'already_credited',correct:5,stars:0});
 serverCredits.add(key);amount+=5;if(lostResponse){lostResponse=false;network=false;throw Error('network lost after commit')}
 return ok({status:'credited',correct:5,stars:5});
}};
const create=()=>createWalletSync({storage,online:()=>network,clientFactory:async()=>{sdkCalls++;return client}});
const proof=(checkpoint='c1',localKey='11')=>({localKey,subject:'matte',checkpoint,answers:Array.from({length:5},(_,i)=>({id:'source-'+i,selected:'answer '+i}))});
(async()=>{
 let count=0;const check=(condition,msg)=>{assert(condition,msg);count++};
 session(null);let w=create();await w.sync();check(w.view('11').mode==='unpaired','no account');check(sdkCalls===0,'no SDK for unpaired account');
 session({id:uid,is_anonymous:true});await w.sync();check(w.view('11').canEarn,'paired');check(w.view('11').profile.available===0,'zero');check(!w.view('9').canEarn,'wrong profile');
 check(w.enqueue(proof('c1','9'))==='unpaired','no cross-profile claim');
 check(w.enqueue({...proof(),answers:proof().answers.slice(0,4)})==='missing-proof','4 answers invalid');
 check(w.enqueue({...proof(),answers:Array(5).fill(proof().answers[0])})==='missing-proof','duplicate sources invalid');
 network=false;await w.sync();check(w.view('11').mode==='offline','offline status');check(w.enqueue(proof())==='queued','persist offline');check(w.view('11').pending===1,'pending');check(w.view('11').profile.available===0,'no optimistic credit');check(calls.length===0,'no offline requests');
 check(w.enqueue(proof())==='queued','pending dedup');check(w.view('11').pending===1,'one pending');
 w=create();check(w.view('11').pending===1,'reload preserves queue');await w.sync();check(w.view('11').canEarn,'cached pairing verified previously');
 network=true;lostResponse=true;await w.sync();check(w.view('11').pending===1,'network loss retains proof');check(amount===5,'backend committed');network=true;await w.sync();check(amount===5,'lost response retry idempotent');check(w.view('11').pending===0&&w.view('11').profile.available===5,'server balance confirmed');
 check(calls[0].args.p_revision===REVISION&&calls[0].args.p_answers[0].id==='source-0','source receipt');
 await w.sync();check(w.view('11').profile.available===5,'no duplicate credit after refresh');
 network=false;await w.sync();check(w.enqueue(proof('c2'))==='queued','new offline receipt');session({id:uid2,is_anonymous:true});network=true;await w.sync();check(w.view('9').canEarn&&!w.view('11').canEarn,'new device bound only to own profile');check(!calls.some(c=>c.uid===uid2&&c.args.p_checkpoint==='c2'),'old queue never forwarded to new account');
 session({id:uid,is_anonymous:true});await w.sync();check(amount===10&&w.view('11').pending===0,'old account syncs only its own proof');
 invalid=true;check(w.enqueue(proof('c3'))==='queued','enqueue invalid backend proof');await w.sync();check(w.view('11').rejected===1&&w.view('11').pending===0,'permanent rejection not silently credited');check(amount===10,'unchanged on rejection');
 invalid=false;pass=false;check(w.enqueue(proof('c4'))==='queued','enqueue local pass');await w.sync();check(w.view('11').notice.status==='not_passed'&&amount===10,'server fail no reward');pass=true;
 session({id:parent,is_anonymous:false});await w.sync();check(w.view('11').role==='parent'&&w.view('11').profile.available===10,'parent sees confirmed balance');check(w.enqueue(proof('c5'))==='unpaired','parent cannot claim as child');
 session({id:uid,is_anonymous:true});await w.sync();unpaired=true;await w.sync();check(!w.view('11').canEarn&&w.view('11').mode==='unpaired','revoked denied');check(w.enqueue(proof('c6'))==='unpaired','revoked no proof');unpaired=false;await w.sync();
 network=false;await w.sync();const langProof={...proof('tyska-block-5'),subject:'tyska',revision:'2.46'};
 check(w.enqueue({...langProof,revision:null})==='missing-proof','mixed snapshot refused');
 check(w.enqueue({...langProof,revision:'2.47'})==='missing-proof','unknown revision refused');
 check(w.enqueue({...langProof,subject:'matte'})==='missing-proof','language revision not used for other subject');
 check(w.enqueue(langProof)==='queued','language revision queued offline');
 check(w.enqueue({...langProof,revision:'2.36'})==='queued','checkpoint dedup across revision');
 check(JSON.parse(storage.getItem(STATE)).items.find(x=>x.subject==='tyska').revision==='2.46','retains original queued revision');
 w=create();network=true;await w.sync();check(calls.some(c=>c.args.p_subject==='tyska'&&c.args.p_revision==='2.46'),'new revision sent after reload');
 session(null);await w.sync();check(!w.view('11').profile&&!w.view('11').canEarn,'logout clears cached binding');
 check(!JSON.stringify(JSON.parse(storage.getItem(STATE))).includes('access_token'),'no copied auth tokens');
 console.log('PASS '+count+' wallet sync scenarios');
})().catch(e=>{console.error(e);process.exit(1)});
