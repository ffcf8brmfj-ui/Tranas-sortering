// Real question bank, synthetic progress and mocked wallet RPC only. Never uses production profiles.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const {recoverDiagnostics,createWalletSync,AUTH,STATE}=require('../wallet-sync.js');
const bank=JSON.parse(fs.readFileSync(path.join(__dirname,'../question-bank-teacher-review-v1.json'),'utf8'));
const textKey=v=>String(v||'').normalize('NFKC').toLowerCase().replace(/[“”‘’]/g,"'").replace(/[^\p{L}\p{N}]+/gu,' ').trim();
const pairedAt='2026-12-22T10:00:00Z',now=Date.parse('2026-12-25T10:00:00Z'),start=Date.parse('2026-12-24T10:00:00Z');
const profiles={'9':3,'11':5,'12':6},fixtures={};let count=0;
function check(condition,label){assert(condition,label);count++}
function history(q,subject,grade,block,topic,i,wrong=false){
 return {id:'runtime-'+subject+'-'+block.id+'-'+(7+i),sourceQuestionId:q.id,textKey:textKey(q.question),correctAnswer:q.answer,selectedAnswer:wrong?q.options.find(a=>a!==q.answer):q.answer,ok:!wrong,sourceTopic:topic,blockId:block.id,grade,subject,mode:'diagnostic',at:start+i};
}
for(const [localKey,grade] of Object.entries(profiles)){
 const progress={};
 for(const [sid,subject] of Object.entries(bank.subjects)){
  const blocks=subject.blocks.filter(b=>b.grade===grade);if(!blocks.length)continue;
  const p={completed:[],history:[]};progress[sid]=p;
  for(let i=0;i<blocks.length;i++){
   if((i+1)%5!==0&&i!==blocks.length-1)continue;
   const b=blocks[i],seen=new Set(),records=blocks.slice(i-i%5,i+1).flatMap(block=>[...block.practiceQuestions,...block.diagnostic.questions].map(q=>({q,block}))).filter(({q})=>{const key=textKey(q.question);if(seen.has(key))return false;seen.add(key);return true}).slice(0,5);
   check(records.length===5,sid+' five catalog questions');
   p.completed.push(b.id);p.history.push({mode:'practice',blockId:b.id},...records.map(({q,block},j)=>history(q,sid,grade,b,block.title,j,j===4)));
  }
 }
 const before=JSON.stringify(progress),receipts=recoverDiagnostics({bank,progress,localKey,pairedAt,now});
 const expected=Object.values(progress).reduce((n,p)=>n+p.completed.length,0);
 check(receipts.length===expected,'all grade '+grade+' checkpoints');check(JSON.stringify(progress)===before,'never mutates progress');
 fixtures[localKey]={progress,receipts};
}
assert.equal(Object.values(fixtures).reduce((n,f)=>n+f.receipts.length,0),83);
const base=fixtures['11'].progress.tyska,checkpoint=base.completed[0],only=()=>({completed:[checkpoint],history:structuredClone(base.history.slice(1,6)),lastDiagnostic:{blockId:checkpoint,passed:true,correct:4,total:5}});
const recover=(p,override={})=>recoverDiagnostics({bank,progress:{tyska:p},localKey:'11',pairedAt,now,...override});
check(recover(only()).length===1,'German historical 4/5');
check(recover(only())[0].revision==='2.46','German active revision');
check(!recover(only(),{pairedAt:'2026-12-25T00:00:00Z'}).length,'no pre-pair payout');
check(!recover(only(),{pairedAt:null}).length,'no unverified pairing');
check(!recover(only(),{localKey:'12'}).length,'no cross-profile recovery');
let p=only();p.completed=[];check(!recover(p).length,'not completed');
p=only();p.history.pop();check(!recover(p).length,'missing answer');
p=only();p.history[0].at=Date.parse(pairedAt)-1;check(!recover(p).length,'one answer before pairing');
p=only();p.history[4].at=now+1;check(!recover(p).length,'future timestamp');
p=only();p.history[2].grade=6;check(!recover(p).length,'wrong grade');
p=only();p.history[1].subject='matte';check(!recover(p).length,'wrong subject');
p=only();p.history[2].selectedAnswer='invented';check(!recover(p).length,'selected answer is not an option');
p=only();p.history[0].ok=false;check(!recover(p).length,'inconsistent score');
p=only();p.history[1].textKey='unknown';check(!recover(p).length,'unrecognized text');
p=only();p.history[0].sourceQuestionId='unknown';check(!recover(p).length,'unrecognized explicit source');
p=only();p.history[1].bankRevision='2.36';check(!recover(p).length,'mismatched revision');
p=only();p.history[1]={...p.history[0],at:start+1};check(!recover(p).length,'duplicate question');
p=only();p.history.push({...p.history[4]});check(!recover(p).length,'ambiguous run not combined');
p=only();p.lastDiagnostic.correct=5;check(!recover(p).length,'inconsistent result');
p=only();p.history[0].sourceQuestionId=null;p.history[0].id=only().history[0].sourceQuestionId;check(recover(p).length===1,'old raw ID');
p=only();p.history[0].sourceQuestionId=null;check(recover(p).length===1,'unique exact legacy runtime source');
p=only();p.history[0].sourceQuestionId=null;p.history[0].sourceTopic='unknown';check(!recover(p).length,'no guessing legacy source');
const uid='11111111-1111-4111-8111-111111111111',other='22222222-2222-4222-8222-222222222222',pid='33333333-3333-4333-8333-333333333333',pid2='44444444-4444-4444-8444-444444444444';
let user={id:uid,is_anonymous:true},network=true,lose=true,paid=new Set(),amount=0,calls=[],snapshotPairedAt=pairedAt,revoked=false;
const map=new Map(),storage={getItem:k=>map.get(k)||null,setItem:(k,v)=>map.set(k,v)};
const ok=data=>({data,error:null});
const session=u=>{user=u;storage.setItem(AUTH,JSON.stringify({user:u}))};session(user);
const client={auth:{getSession:async()=>ok({session:{user}}),getUser:async()=>ok({user})},rpc:async(name,args)=>{
 if(name==='aa_wallet_snapshot'){
  if(revoked)return {error:{code:'42501'}};
  const profile={id:user.id===uid?pid:pid2,local_key:user.id===uid?'11':'12',grade:user.id===uid?5:6,earned:amount,available:amount,reserved:0,spent:0};
  return ok({role:'child',profiles:[profile],paired_at:snapshotPairedAt});
 }
 assert.equal(name,'aa_claim_diagnostic');calls.push({uid:user.id,args});
 const k=user.id+'|'+args.p_subject+'|'+args.p_checkpoint;
 if(paid.has(k))return ok({status:'already_credited',correct:4,stars:0});
 paid.add(k);amount+=5;
 if(lose){lose=false;throw Error('response lost after server commit')}
 return ok({status:'credited',correct:4,stars:5});
}};
const create=()=>createWalletSync({storage,online:()=>network,clientFactory:async()=>client,getRecoveryReceipts:b=>recoverDiagnostics({bank,progress:{tyska:only()},localKey:b.profile.local_key,pairedAt:b.pairedAt,now})});
(async()=>{
 let w=create();snapshotPairedAt=null;await w.sync();check(calls.length===0,'no server pairing date, no recovery');
 snapshotPairedAt=pairedAt;network=false;await w.sync();check(calls.length===0,'offline does not claim');
 network=true;await w.sync();check(amount===5&&w.view('11').pending===1,'lost response preserves recovered proof');
 w=create();await w.sync();check(amount===5&&w.view('11').pending===0&&w.view('11').profile.available===5,'recovery confirmed, no double credit');
 const n=calls.length;await w.sync();await w.sync();check(calls.length===n,'resolved checkpoint not resubmitted every sync');
 session({id:other,is_anonymous:true});await w.sync();check(calls.length===n,'other profile never receives earlier history');
 session({id:uid,is_anonymous:true});revoked=true;await w.sync();check(!w.view('11').canEarn&&calls.length===n,'revoked device denied');
 revoked=false;await w.sync();check(calls.length===n,'persistent resolved marker');
 check(!JSON.stringify(JSON.parse(storage.getItem(STATE))).includes('access_token'),'no credentials copied');

 // Re-pairing on the same browser: old proof or fully verified interval only,
 // same actual server profile ID, never merely same local profile key.
 for(const localKey of Object.keys(profiles)){
  const proof=fixtures[localKey].receipts[0],grade=profiles[localKey];
  for(const scenario of ['history','pending','different-profile','gap','fresh-browser']){
   const st=new Map(),storage={getItem:k=>st.get(k)||null,setItem:(k,v)=>st.set(k,v)};
   let current=uid,profileId=pid,pair=pairedAt,history=false,earned=0,attempts=0,lost=false;
   const setUser=(id)=>{current=id;storage.setItem(AUTH,JSON.stringify({user:{id,is_anonymous:true}}))};setUser(uid);
   const sdk={auth:{getSession:async()=>ok({session:{user:{id:current,is_anonymous:true}}}),getUser:async()=>ok({user:{id:current,is_anonymous:true}})},rpc:async(name,args)=>{
    if(name==='aa_wallet_snapshot')return ok({role:'child',profiles:[{id:profileId,local_key:localKey,grade,earned,available:earned,reserved:0,spent:0}],paired_at:pair});
    assert.equal(name,'aa_claim_diagnostic');assert.equal(args.p_checkpoint,proof.checkpoint);attempts++;
    if(earned)return ok({status:'already_credited',correct:4,stars:0});earned=5;
    if(scenario==='pending'&&!lost){lost=true;throw Error('response lost')}
    return ok({status:'credited',correct:4,stars:5});
   }};
   const make=()=>createWalletSync({storage,clientFactory:async()=>sdk,getRecoveryReceipts:b=>history?recoverDiagnostics({bank,progress:{[proof.subject]:fixtures[localKey].progress[proof.subject]},localKey,pairedAt:b.pairedAt,now}).filter(r=>r.checkpoint===proof.checkpoint):[]});
   let wallet=make();await wallet.sync();
   if(scenario==='pending'){history=true;await wallet.sync();check(earned===5&&wallet.view(localKey).pending===1,'old pending '+localKey);history=false;}
   else history=true;
   if(scenario==='gap'){const state=JSON.parse(storage.getItem(STATE));state.verifiedBindings[0].verifiedThrough=start-1;state.binding.verifiedThrough=start-1;storage.setItem(STATE,JSON.stringify(state));}
   if(scenario==='fresh-browser')st.delete(STATE);
   if(scenario==='different-profile')profileId=pid2;
   setUser(other);pair='2026-12-25T00:00:00Z';wallet=make();await wallet.sync();
   const allowed=['history','pending'].includes(scenario);
   check(earned===(allowed?5:0),scenario+' amount '+localKey);
   check(attempts===(scenario==='pending'?2:allowed?1:0),scenario+' requests '+localKey);
   const before=attempts;await wallet.sync();check(attempts===before,scenario+' retry '+localKey);
  }
 }
 console.log('PASS '+count+' wallet recovery checks, all 83 checkpoints in 12 subjects for grades 3/5/6');
})().catch(e=>{console.error(e);process.exit(1)});
