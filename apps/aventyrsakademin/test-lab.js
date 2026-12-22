(function(root){
'use strict';
const AUTH_PARENT='aventyrsakademin-wallet-auth-v1';
const AUTH_TEST='aventyrsakademin-test-auth-v1';
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
function expect(r){if(!r||r.error)throw r?.error||new Error('Servern svarade inte.');return r.data}
function labError(message,code){return Object.assign(new Error(message),{code})}
function snapshot(s,role){if(!s||s.test_mode!==true||s.role!==role||!Array.isArray(s.profiles)||s.profiles.length!==1||!UUID.test(s.profiles[0].id)||s.profiles[0].grade!==6||!Array.isArray(s.rewards)||!Array.isArray(s.requests))throw Error('Fel testfamilj. Inget har skickats.');return s}
function createLabController(parent,child,sample,randomId){
 const rpc=(client,name,args)=>client.rpc(name,args).then(expect);
 async function user(client){const s=expect(await client.auth.getSession());if(!s?.session)return null;return expect(await client.auth.getUser())?.user||null}
 async function parentSnapshot(){const u=await user(parent);if(!u||u.is_anonymous===true)throw new Error('Logga in som förälder i Familjens konto.');return snapshot(await rpc(parent,'aa_test_snapshot'),'parent')}
 async function childSnapshot(expected){const u=await user(child);if(!u||u.is_anonymous!==true)throw labError('Testbarnet är inte inloggat.','TEST_NO_SESSION');const s=snapshot(await rpc(child,'aa_test_snapshot'),'child');if(s.profiles[0].id!==expected)throw labError('Testbarnet hör till en annan testfamilj.','TEST_MISMATCH');return s}
 async function inspect(){const u=await user(parent);if(!u||u.is_anonymous===true)return {role:'signed-out'};let p;
  try{p=await parentSnapshot()}catch(e){if(e?.code==='42501'&&e.message==='Family not found')return {role:'setup'};throw e}
  try{return {role:'ready',parent:p,child:await childSnapshot(p.profiles[0].id)}}catch(e){if(!['42501','TEST_NO_SESSION','TEST_MISMATCH'].includes(e?.code))throw e;return {role:'pair',parent:p}}
 }
 async function start(){const u=await user(parent);if(!u||u.is_anonymous===true)throw Error('Logga in som förälder först.');await rpc(parent,'aa_test_create');const p=await parentSnapshot();
  try{return {role:'ready',parent:p,child:await childSnapshot(p.profiles[0].id)}}catch(e){
   if(!['42501','TEST_NO_SESSION','TEST_MISMATCH'].includes(e?.code))throw e;
   // Only the deliberately separate test auth storage is signed out.
   if(await user(child))expect(await child.auth.signOut({scope:'local'}));
   const invite=await rpc(parent,'aa_test_new_pairing',{p_profile:p.profiles[0].id});
   if(!UUID.test(invite?.code))throw new Error('Testkoden kunde inte skapas.');
   const result=expect(await child.auth.signInAnonymously({options:{data:{aa_pairing_code:invite.code}}}));
   if(result?.user?.is_anonymous!==true)throw Error('Testbarnets session kunde inte skapas.');
   const id=await rpc(child,'aa_pair_device',{p_code:invite.code});
   if(id!==p.profiles[0].id)throw Error('Fel testprofil.');
   return inspect();
  }
 }
 async function ready(){const s=await inspect();if(s.role!=='ready')throw new Error('Starta testkontot först.');return s}
 async function claim(correct){const s=await ready();if(![3,5].includes(correct)||sample.questions?.length!==5||new Set(sample.questions.map(q=>q.id)).size!==5)throw Error('Ogiltigt testunderlag.');
  const answers=sample.questions.map((q,i)=>({id:q.id,selected:i<correct?q.answer:q.options.find(x=>x!==q.answer)}));
  const result=await rpc(child,'aa_test_claim',{p_revision:sample.revision,p_subject:sample.subject,p_checkpoint:sample.checkpoint,p_answers:answers});
  if(!['credited','already_credited','not_passed'].includes(result?.status))throw Error('Ogiltigt diagnossvar.');
  return {result,state:await ready()}
 }
 async function createReward(){const s=await ready();const existing=s.parent.rewards.find(r=>r.title==='Testbelöning'&&r.price===3&&r.active);
  if(!existing)await rpc(parent,'aa_test_set_reward',{p_user_reward:null,p_title:'Testbelöning',p_price:3,p_active:true});return ready()
 }
 const requestKeys=new Map();
 async function request(rewardId){const s=await ready();if(!s.child.rewards.some(r=>r.id===rewardId&&r.active))throw Error('Belöningen hör inte till testkontot.');
  if(!requestKeys.has(rewardId))requestKeys.set(rewardId,randomId());
  await rpc(child,'aa_test_request',{p_reward:rewardId,p_key:requestKeys.get(rewardId)});requestKeys.delete(rewardId);return ready()
 }
 async function decide(id,approved){const s=await ready();if(!s.parent.requests.some(r=>r.id===id&&r.status==='pending'))throw Error('Begäran hör inte till testkontot.');
  await rpc(parent,'aa_test_decide',{p_request:id,p_approve:approved===true});return ready()
 }
 async function reset(){await parentSnapshot();await rpc(parent,'aa_test_reset');requestKeys.clear();return inspect()}
 return {inspect,start,claim,createReward,request,decide,reset};
}
const api={createLabController,AUTH_PARENT,AUTH_TEST};
if(typeof module==='object'&&module.exports)module.exports=api;else root.AATestLab=api;
})(typeof globalThis==='object'?globalThis:this);
