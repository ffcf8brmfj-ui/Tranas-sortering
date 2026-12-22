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
function createWalletSync({storage,clientFactory,onChange=()=>{},online=()=>true,onVerifiedChild=null}){
 let session=null,sessionUid=null,mode='loading',running=null,rerun=false,client=null,problem='',lastResult=null;
 function read(){try{const p=JSON.parse(storage.getItem(STATE)||'{}');return {binding:p.binding||null,items:Array.isArray(p.items)?p.items:[],notice:p.notice||null}}catch{return {binding:null,items:[],notice:null}}}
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
 function enqueue({localKey,subject,checkpoint,answers,revision=REVISION}){
  const b=binding();
  if(!b||b.profile.local_key!==localKey)return 'unpaired';
  if(!validAnswers(answers)||typeof subject!=='string'||typeof checkpoint!=='string'||(revision!==REVISION&&!(revision==='2.46'&&['franska','tyska'].includes(subject))))return 'missing-proof';
  const r=read(),key=subject+'|'+checkpoint;
  if(r.items.some(i=>matches(i,b)&&i.key===key&&i.status==='pending'))return 'queued';
  // Rejected records may be replaced by a new complete attempt, never by a different account.
  const item={key,uid:b.uid,profileId:b.profile.id,localKey,revision,subject,checkpoint,answers:answers.map(a=>({id:a.id,selected:a.selected})),status:'pending'};
  r.items=r.items.filter(i=>!(matches(i,b)&&i.key===key));r.items.push(item);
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
   const b={uid:user.id,profile:snap.profiles[0]};let r=read();r.binding=b;write(r);
   if(authUid()!==user.id){session=null;mode='unpaired';return}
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
    const latest=read();latest.items=latest.items.filter(i=>!(matches(i,b)&&i.key===item.key));latest.notice={uid:b.uid,profileId:b.profile.id,localKey:item.localKey,status,stars:response.stars};write(latest);lastResult=status;
   }
   if(todo.length){
    const fresh=expect(await client.rpc('aa_wallet_snapshot'));
    if(fresh?.role!=='child'||fresh.profiles?.length!==1||!validProfile(fresh.profiles[0])||fresh.profiles[0].id!==b.profile.id)throw new Error('Kontot har ändrats');
    session=fresh;r=read();r.binding={uid:b.uid,profile:fresh.profiles[0]};write(r);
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
const api={createWalletSync,validAnswers,REVISION,AUTH,STATE};
if(typeof module==='object'&&module.exports)module.exports=api;else root.AAWalletSync=api;
})(typeof globalThis==='object'?globalThis:this);
