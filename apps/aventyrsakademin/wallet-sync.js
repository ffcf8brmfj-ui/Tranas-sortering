/* Spargris: lokala kvitton är väntande, enbart servern bokför stjärnor. */
(function(root){
'use strict';
const AUTH='aventyrsakademin-wallet-auth-v1', STATE='aventyrsakademin-wallet-sync-v1';
const PROJECT='https://llxsqbvbrocjexrdxhqk.supabase.co', KEY='sb_publishable_EZo68_Ix-mScmb9iwcqlHg_qDuxDoHv';
const REVISION='2.36', UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const PROFILES={'9':3,'11':5,'12':6};
function expect(r){if(!r||r.error)throw r?.error||new Error('Servern svarade inte');return r.data}
function validProfile(p){return p&&UUID.test(p.id)&&PROFILES[p.local_key]===p.grade&&['earned','available','reserved','spent'].every(k=>Number.isSafeInteger(p[k])&&p[k]>=0)}
function validAnswers(a){return Array.isArray(a)&&a.length===5&&a.every(x=>x&&typeof x.id==='string'&&x.id.length>0&&x.id.length<250&&typeof x.selected==='string'&&x.selected.length<2000)&&new Set(a.map(x=>x.id)).size===5}

/* Recover only a completed checkpoint with all five real, consecutive local answers
   after the current device was paired. No answer is inferred from a score or invented. */
function textKey(value){return String(value||'').normalize('NFKC').toLowerCase().replace(/[“”‘’]/g,"'").replace(/[^\p{L}\p{N}]+/gu,' ').trim()}
function validRevision(revision,subject){return revision===REVISION||revision==='2.59'||(revision==='2.46'&&['franska','tyska'].includes(subject))}
function validTimes(times,since,now=Date.now()){return since!==null&&Array.isArray(times)&&times.length===5&&times.every(t=>Number.isSafeInteger(t)&&t>=since&&t<=now)}
function pairedTime(value){const t=typeof value==='string'?Date.parse(value):NaN;return Number.isFinite(t)?t:null}
function recoverDiagnostics({bank,progress,localKey,pairedAt,now=Date.now()}){
 const grade=PROFILES[localKey],since=pairedTime(pairedAt),out=[];
 if(!grade||since===null||!Number.isFinite(now)||since>now||!bank?.subjects||!progress)return out;
 for(const [subject,p] of Object.entries(progress)){
  const blocks=bank.subjects[subject]?.blocks?.filter(b=>b.grade===grade)||[],pool=bank.__candidatePools?.[subject];
  if(!blocks.length||!Array.isArray(p?.history)||!Array.isArray(p.completed))continue;
  const activeRecords=pool?[...pool.byBlock.values()].flat().filter(r=>r.block.grade===grade||(subject==='matte'&&[3,5].includes(grade)&&[3,5].includes(r.block.grade))):bank.subjects[subject].blocks.filter(b=>b.grade===grade||(subject==='matte'&&[3,5].includes(grade)&&[3,5].includes(b.grade))).flatMap(block=>[...(block.practiceQuestions||[]),...(block.diagnostic?.questions||[])].map(q=>({q,block})));
  const records=[...activeRecords,...(bank.__legacyRecords?.[subject]||[]).filter(r=>r.block.grade===grade||(subject==='matte'&&[3,5].includes(grade)&&[3,5].includes(r.block.grade)))];
  const byId=new Map();for(const r of records){const id=r.q.id;if(!byId.has(id))byId.set(id,[]);byId.get(id).push(r)}
  const candidates=new Map();
  for(let i=0;i<p.history.length;){
   const first=p.history[i];if(first?.mode!=='diagnostic'){i++;continue}
   let end=i+1;while(end<p.history.length&&p.history[end]?.mode==='diagnostic'&&p.history[end]?.blockId===first.blockId)end++;
   const run=p.history.slice(i,end);i=end;
   const checkpoint=first.blockId,index=blocks.findIndex(b=>b.id===checkpoint);
   if(run.length!==5||index<0||((index+1)%5!==0&&index!==blocks.length-1)||!p.completed.includes(checkpoint))continue;
   if(!run.every((h,j)=>h.subject===subject&&h.grade===grade&&Number.isSafeInteger(h.at)&&h.at>=since&&h.at<=now&&(!j||h.at>=run[j-1].at)&&typeof h.textKey==='string'&&h.textKey&&typeof h.correctAnswer==='string'&&typeof h.selectedAnswer==='string'&&typeof h.ok==='boolean'))continue;
   const topics=new Set(blocks.slice(index-index%5,index+1).map(b=>b.title));
   const answers=[],revisions=new Set(),seen=new Set();let correct=0;
   for(const h of run){
    const same=r=>r&&textKey(r.q.question)===h.textKey&&r.q.answer===h.correctAnswer&&r.q.options?.includes(h.selectedAnswer)&&h.ok===(h.selectedAnswer===r.q.answer)&&(h.bankRevision?h.bankRevision===(r.q.bankRevision||REVISION):(r.q.bankRevision||REVISION)!=='2.59');
    const matching=(byId.get(h.sourceQuestionId||h.id)||[]).filter(same);let record=matching.length===1?matching[0]:null;
    // Older normalized runtime slots lacked source IDs. Only a unique matching
    // question/answer/selected option in the original topic can identify one.
    if(!record&&!h.sourceQuestionId&&typeof h.id==='string'&&h.id.startsWith('runtime-')&&typeof h.sourceTopic==='string'){
     const matches=records.filter(r=>r.block.title===h.sourceTopic&&same(r));
     if(matches.length===1)record=matches[0];
    }
    if(!same(record)||!topics.has(record.block.title)||seen.has(h.textKey))break;
    seen.add(h.textKey);revisions.add(record.q.bankRevision||REVISION);answers.push({id:record.q.id,selected:h.selectedAnswer});if(h.ok)correct++;
   }
   const revision=[...revisions][0];
   if(!validAnswers(answers)||revisions.size!==1||!validRevision(revision,subject)||correct<4)continue;
   if(p.lastDiagnostic?.blockId===checkpoint&&(p.lastDiagnostic.passed!==true||p.lastDiagnostic.total!==5||p.lastDiagnostic.correct!==correct))continue;
   candidates.set(checkpoint,{localKey,subject,checkpoint,revision,answers,answeredAt:run.map(h=>h.at)});
  }
  out.push(...candidates.values());
 }
 return out;
}

function createWalletSync({storage,clientFactory,onChange=()=>{},online=()=>true,onVerifiedChild=null,getRecoveryReceipts=null}){
 let session=null,sessionUid=null,mode='loading',running=null,rerun=false,client=null,problem='',lastResult=null;
 function read(){try{const p=JSON.parse(storage.getItem(STATE)||'{}');return {binding:p.binding||null,items:Array.isArray(p.items)?p.items:[],notice:p.notice||null,resolved:Array.isArray(p.resolved)?p.resolved:[],verifiedBindings:Array.isArray(p.verifiedBindings)?p.verifiedBindings:[]}}catch{return {binding:null,items:[],notice:null,resolved:[],verifiedBindings:[]}}}
 function write(state){storage.setItem(STATE,JSON.stringify(state))}
 function storedUser(){try{const u=JSON.parse(storage.getItem(AUTH)||'null')?.user;return u&&UUID.test(u.id)?u:null}catch{return null}}
 function authUid(){const u=storedUser();return u?.is_anonymous===true?u.id:null}
 function binding(){const b=read().binding;return b&&b.uid===authUid()&&UUID.test(b.uid)&&validProfile(b.profile)?b:null}
 function matches(item,b){return !!b&&item.uid===b.uid&&item.profileId===b.profile.id&&item.localKey===b.profile.local_key}
 function view(localKey){
  const b=binding(),r=read(),live=session&&mode==='online'&&sessionUid===storedUser()?.id,p=live?session.profiles.find(p=>p.local_key===localKey):b?.profile.local_key===localKey?b.profile:null;
  const items=r.items.filter(i=>matches(i,b)&&i.localKey===localKey),notice=r.notice&&matches(r.notice,b)&&r.notice.localKey===localKey?r.notice:null;
  const role=live?session.role:b?'child':mode==='unpaired'?'unpaired':null;
  return {mode,role,profile:p||null,canEarn:!!b&&b.profile.local_key===localKey,pairedKey:b?.profile.local_key||null,pending:items.filter(i=>i.status==='pending').length,rejected:items.filter(i=>i.status==='rejected').length,notice,problem,lastResult};
 }
 function emit(){try{onChange()}catch{}}
 function clearBinding(){const r=read();r.binding=null;try{write(r)}catch{}}
 function signature(answers){return JSON.stringify(answers.map(a=>[a.id,a.selected]).sort((a,b)=>a[0].localeCompare(b[0])))}
 function addReceipt(r,b,{localKey,subject,checkpoint,answers,revision=REVISION,answeredAt},recovery=false){
  if(!b||b.profile.local_key!==localKey)return 'unpaired';
  if(!validAnswers(answers)||typeof subject!=='string'||typeof checkpoint!=='string'||!validRevision(revision,subject))return 'missing-proof';
  const key=subject+'|'+checkpoint,prior=r.items.find(i=>matches(i,b)&&i.key===key),sig=signature(answers);
  if(r.resolved.some(i=>matches(i,b)&&i.key===key&&(i.status!=='not_passed'||i.signature===sig)))return 'already-resolved';
  if(prior?.status==='pending')return 'queued';
  if(recovery&&prior?.status==='rejected'&&prior.revision===revision&&validAnswers(prior.answers)&&signature(prior.answers)===sig)return 'rejected';
  const item={key,uid:b.uid,profileId:b.profile.id,localKey,revision,subject,checkpoint,answers:answers.map(a=>({id:a.id,selected:a.selected})),status:'pending',...(Array.isArray(answeredAt)?{answeredAt:[...answeredAt]}:{})};
  r.items=r.items.filter(i=>!(matches(i,b)&&i.key===key));r.items.push(item);return 'queued';
 }
 function enqueue(proof){
  const b=binding();
  if(proof.answeredAt!==undefined){
   const since=pairedTime(b?.pairedAt);
   if(since===null)return 'awaiting-verification';
   if(!validTimes(proof.answeredAt,since))return 'awaiting-verification';
  }
  const r=read(),result=addReceipt(r,b,proof);
  if(result!=='queued')return result;
  try{write(r)}catch{return 'storage-error'}
  emit();void sync();return 'queued';
 }
 async function refresh(){
  if(!online()){mode='offline';problem='';session=null;emit();return}
  mode='checking';emit();
  try{
   if(!storage.getItem(AUTH)){clearBinding();session=null;mode='unpaired';problem='';return}
   client=client||await clientFactory();
   if(!client)throw new Error('Kontoservern kunde inte laddas');
   const local=expect(await client.auth.getSession())?.session;
   if(!local){clearBinding();session=null;mode='unpaired';problem='';return}
   const user=expect(await client.auth.getUser())?.user;
   if(!user||!UUID.test(user.id))throw new Error('Inloggningen kunde inte verifieras');
   let snap;
   try{snap=expect(await client.rpc('aa_wallet_snapshot'))}catch(e){if(e?.code==='42501'){clearBinding();session=null;mode='unpaired';problem='Koppla mobilen igen.';return}throw e}
   if(!snap||!Array.isArray(snap.profiles)||!snap.profiles.every(validProfile)||snap.role!==(user.is_anonymous===true?'child':'parent')||(snap.role==='child'&&snap.profiles.length!==1))throw new Error('Ogiltigt kontosvar');
   session=snap;sessionUid=user.id;
   if(snap.role==='parent'){clearBinding();mode='online';problem='';return}
   const b={uid:user.id,profile:snap.profiles[0],pairedAt:snap.paired_at||null,verifiedThrough:Date.now()};let r=read();
   // Only the same server profile on this browser may reuse a previous verified pairing.
   // Save evidence before a logout or a later pairing replaces the active binding.
   const remember=old=>{if(!old||!UUID.test(old.uid)||!validProfile(old.profile)||pairedTime(old.pairedAt)===null||!Number.isSafeInteger(old.verifiedThrough)||old.verifiedThrough<pairedTime(old.pairedAt)||old.verifiedThrough>Date.now())return;const entry={uid:old.uid,profileId:old.profile.id,localKey:old.profile.local_key,pairedAt:old.pairedAt,verifiedThrough:old.verifiedThrough};const previous=r.verifiedBindings.find(v=>v&&v.uid===entry.uid&&v.profileId===entry.profileId&&v.localKey===entry.localKey&&v.pairedAt===entry.pairedAt);if(previous)previous.verifiedThrough=Math.max(previous.verifiedThrough||0,entry.verifiedThrough);else r.verifiedBindings.push(entry)};
   remember(r.binding);remember(b);r.binding=b;write(r);
   if(authUid()!==user.id){session=null;mode='unpaired';return}
   // Recovery runs only with a server-confirmed current device and pairing time.
   if(getRecoveryReceipts&&pairedTime(b.pairedAt)!==null){
    const prior=r.verifiedBindings.filter(v=>v&&v.profileId===b.profile.id&&v.localKey===b.profile.local_key&&UUID.test(v.uid)&&pairedTime(v.pairedAt)!==null&&Number.isSafeInteger(v.verifiedThrough)&&v.verifiedThrough>=pairedTime(v.pairedAt)&&v.verifiedThrough<=Date.now());
    // Pending proof with original verified timestamps survives a new anonymous session on this profile.
    for(const item of [...r.items]){if(item.uid===b.uid||item.profileId!==b.profile.id||item.localKey!==b.profile.local_key||item.status!=='pending')continue;const old=prior.find(v=>v.uid===item.uid&&validTimes(item.answeredAt,pairedTime(v.pairedAt)));if(old)addReceipt(r,b,item,true)}
    let receipts=[];try{receipts=getRecoveryReceipts(b)}catch{}
    if(Array.isArray(receipts))for(const proof of receipts)addReceipt(r,b,proof,true);
    // Historical recovery from a previous pairing is bounded by the last online verification.
    for(const old of prior){if(old.uid===b.uid)continue;let recovered=[];try{recovered=getRecoveryReceipts({...b,pairedAt:old.pairedAt})}catch{}if(Array.isArray(recovered))for(const proof of recovered)if(validTimes(proof.answeredAt,pairedTime(old.pairedAt),old.verifiedThrough))addReceipt(r,b,proof,true)}
    write(r)
   }
   const todo=r.items.filter(i=>matches(i,b)&&i.status==='pending');
   for(const item of todo){
    // Re-check the local session before each request. Backend additionally verifies active device.
    if(authUid()!==b.uid)break;
    let response;
    try{response=expect(await client.rpc('aa_claim_diagnostic',{p_revision:item.revision,p_subject:item.subject,p_checkpoint:item.checkpoint,p_answers:item.answers}));}
    catch(e){
     if(e?.code==='42501'){clearBinding();session=null;mode='unpaired';problem='Enheten behöver kopplas igen.';return}
     if(e?.code!=='22023')throw e;
     const latest=read();latest.items=latest.items.map(i=>matches(i,b)&&i.key===item.key?{...i,status:'rejected'}:i);latest.notice={uid:b.uid,profileId:b.profile.id,localKey:item.localKey,status:'rejected'};write(latest);continue;
    }
    const status=response?.status;
    if(!['credited','already_credited','not_passed'].includes(status)||!Number.isInteger(response.correct)||(status==='credited'&&(response.stars!==5||response.correct<4))||(status==='already_credited'&&(response.stars!==0||response.correct<4))||(status==='not_passed'&&(response.stars!==0||response.correct>=4)))throw new Error('Ogiltigt svar från spargrisen');
    const latest=read();latest.items=latest.items.filter(i=>!(matches(i,b)&&i.key===item.key));latest.notice={uid:b.uid,profileId:b.profile.id,localKey:item.localKey,status,stars:response.stars};latest.resolved=latest.resolved.filter(i=>!(matches(i,b)&&i.key===item.key));latest.resolved.push({uid:b.uid,profileId:b.profile.id,localKey:item.localKey,key:item.key,status,signature:status==='not_passed'?signature(item.answers):null});write(latest);lastResult=status;
   }
   if(todo.length){
    const fresh=expect(await client.rpc('aa_wallet_snapshot'));
    if(fresh?.role!=='child'||fresh.profiles?.length!==1||!validProfile(fresh.profiles[0])||fresh.profiles[0].id!==b.profile.id)throw new Error('Kontot har ändrats');
    session=fresh;r=read();r.binding={uid:b.uid,profile:fresh.profiles[0],pairedAt:fresh.paired_at||null,verifiedThrough:Date.now()};write(r);
   }
   if(authUid()!==b.uid){session=null;mode='unpaired';return}
   mode='online';problem='';
   if(onVerifiedChild){try{void Promise.resolve(onVerifiedChild(client,b)).catch(()=>{})}catch{}}
  }catch(e){mode='offline';session=null;problem='Kontakten med spargrisen saknas. Försök igen när du har internet.'}
  finally{emit()}
 }
 function sync(){if(running){rerun=true;return running}running=(async()=>{do{rerun=false;await refresh()}while(rerun)})().finally(()=>{running=null});return running}
 return {view,enqueue,sync};
}
const api={createWalletSync,recoverDiagnostics,validAnswers,REVISION,AUTH,STATE};
if(typeof module==='object'&&module.exports)module.exports=api;else root.AAWalletSync=api;
})(typeof globalThis==='object'?globalThis:this);
