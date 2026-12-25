/* Server-authoritative Kunskapsduellen. No local score, result, clock or answer queue. */
(function(root){'use strict';
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const STATES=['invited','active','complete','expired','declined','cancelled'];
const SUBJECTS={matte:'Matematik',logik:'Logik',engelska:'Engelska',allmanbildning:'Allmänbildning',geografi:'Geografi',historia:'Historia',fysik:'Fysik',kemi:'Kemi',biologi:'Biologi',samhallskunskap:'Samhällskunskap'};
function validSnapshot(s){
 if(!s||!UUID.test(s.member)||s.me?.id!==s.member||!Array.isArray(s.board)||!Array.isArray(s.matches)||!Number.isFinite(Date.parse(s.server_time)))return false;
 if(!s.board.every(x=>UUID.test(x.id)&&typeof x.name==='string'&&Number.isSafeInteger(x.rating)&&Number.isSafeInteger(x.place)&&Number.isSafeInteger(x.played)&&Number.isSafeInteger(x.wins)))return false;
 if(s.match===null)return true;
 const m=s.match;if(!m||!UUID.test(m.id)||!STATES.includes(m.state)||!UUID.test(m.other?.id)||!Number.isSafeInteger(m.my_answered)||!Number.isSafeInteger(m.their_answered))return false;
 if(m.state!=='complete'&&(m.results!==null||m.rating!==null))return false;
 if(m.state==='active'&&m.question){const q=m.question;if(!Number.isSafeInteger(q.position)||q.position!==m.my_answered+1||typeof q.id!=='string'||typeof q.prompt!=='string'||!SUBJECTS[q.subject]||!Array.isArray(q.options)||q.options.length!==4||new Set(q.options).size!==4||q.options.some(o=>typeof o!=='string')||'answer'in q||'explanation'in q)return false;}
 if(m.state==='complete'&&(!Array.isArray(m.results)||!m.rating||!UUID.test(m.winner)))return false;
 return true;
}
function createController({rpc,onChange=()=>{},requestId=()=>crypto.randomUUID()}){
 let state=null,member=null,busy=false,needsRefresh=false,error='',closed=false;
 const view=()=>({state,busy,needsRefresh,error,closed});
 function emit(){try{onChange(view())}catch{}}
 function destroy(){closed=true;state=null;member=null;busy=false;needsRefresh=true;error='Spelarkontot ändrades. Öppna Mästarligan igen.';emit()}
 async function run(action,payload={}){
  if(closed||busy||(action!=='status'&&(!member||needsRefresh)))return false;
  busy=true;error='';emit();
  try{
   const next=await rpc(action,{...(member?{member}:{}),...payload});
   if(closed)return false;
   if(!validSnapshot(next)||(member&&next.member!==member)){destroy();return false}
   state=next;member=next.member;needsRefresh=false;return true;
  }catch(e){
   if(closed)return false;
   if(e?.code==='42501'||e?.code==='session_changed'){destroy();return false}
   needsRefresh=true;
   error=e?.code==='22023'||e?.code==='22P02'?'Åtgärden kunde inte genomföras. Hämta aktuell duellstatus.':'Ingen säker bekräftelse från servern. Synka innan du fortsätter.';
   return false;
  }finally{if(!closed){busy=false;emit()}}
 }
 function refresh(match=state?.match?.id){return run('status',match?{match}:{})}
 function invite(opponent){if(!state||!UUID.test(opponent)||opponent===member)return false;return run('invite',{opponent,request:requestId()})}
 function act(action,match=state?.match?.id){if(!['accept','decline','cancel'].includes(action)||!UUID.test(match))return false;return run(action,{match})}
 function answer(selected){const m=state?.match,q=m?.question;if(m?.state!=='active'||!q||!q.options.includes(selected))return false;return run('answer',{match:m.id,position:q.position,question:q.id,selected,request:requestId()})}
 return {view,refresh,invite,act,answer,destroy};
}
const api={createController,validSnapshot,SUBJECTS};
if(typeof module==='object'&&module.exports)module.exports=api;else root.AADuel=api;
})(typeof globalThis==='object'?globalThis:this);
