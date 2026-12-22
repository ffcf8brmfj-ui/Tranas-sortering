/* Belöningsbutiken: servern är enda källa för saldon och beslut. */
(function(root){
'use strict';
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const KEY='aventyrsakademin-reward-pending-v1:';
function expect(r){if(!r||r.error)throw r?.error||new Error('Servern svarade inte.');return r.data}
function offer(title,price){title=String(title??'').trim();const value=Number(price);if(!title||title.length>80||!Number.isSafeInteger(value)||value<1||value>1000000)throw new Error('Ange ett namn och ett helt stjärnpris mellan 1 och 1 000 000.');return {title,price:value}}
function createShop({client,inspect,storage,uuid,online=()=>true}){
 let busy=false;
 function requireOnline(){if(!online())throw new Error('Ingen internetanslutning. Försök igen online.')}
 function validState(s,role){if(s?.role!==role||!UUID.test(s.uid)||s.snapshot?.test_mode!==false||!Array.isArray(s.snapshot.rewards)||!Array.isArray(s.snapshot.requests)||!Array.isArray(s.snapshot.profiles))throw new Error('Kontot saknar behörighet eller har ändrats.');return s}
 async function fresh(role,expected){requireOnline();const s=validState(await inspect(),role);if(expected&&(s.uid!==expected.uid||(role==='child'&&s.snapshot.profiles[0]?.id!==expected.snapshot.profiles[0]?.id)))throw new Error('Kontot har ändrats. Ladda om sidan.');return s}
 function pendingKey(s){validState(s,'child');const p=s.snapshot.profiles[0];if(!UUID.test(p?.id))throw new Error('Barnprofilen kunde inte verifieras.');return KEY+s.uid+':'+p.id}
 function pending(s){const raw=storage.getItem(pendingKey(s));if(!raw)return null;let p;try{p=JSON.parse(raw)}catch{}if(!UUID.test(p?.id)||!UUID.test(p?.key)||!p.title||!Number.isSafeInteger(p.price)||p.price<1)throw new Error('Ett lokalt belöningskvitto kunde inte läsas. Kontakta en förälder.');return p}
 async function locked(fn){if(busy)throw new Error('En åtgärd pågår redan.');busy=true;try{return await fn()}finally{busy=false}}
 const rpc=async(name,args)=>expect(await client.rpc(name,args));
 async function request(expected,reward){return locked(async()=>{
  const s=await fresh('child',expected),sk=pendingKey(s);let p=pending(s);
  if(p&&reward)throw new Error('Bekräfta först den tidigare begäran.');
  if(!p){
   if(!reward)throw new Error('Ingen tidigare begäran att bekräfta.');
   const actual=s.snapshot.rewards.find(r=>r.id===reward.id&&r.active);
   if(!actual||actual.price!==reward.price||actual.title!==reward.title)throw new Error('Belöningen har ändrats. Kontrollera det nya erbjudandet.');
   if(s.snapshot.profiles[0].available<actual.price)throw new Error('Du har inte tillräckligt med tillgängliga stjärnor.');
   p={id:actual.id,key:uuid(),title:actual.title,price:actual.price};
   if(!UUID.test(p.key))throw new Error('Begäran kunde inte förberedas.');
   storage.setItem(sk,JSON.stringify(p)); // persist before dispatch, fail closed if storage fails
  }
  let id;
  try{id=await rpc('aa_shop_request',{p_reward:p.id,p_key:p.key,p_price:p.price,p_title:p.title})}
  catch(e){if(['Offer changed','Reward unavailable','Insufficient available stars','Request key already used','Invalid offer'].includes(e?.message)&&pending(s)?.key===p.key)storage.removeItem(sk);throw e}
  if(!UUID.test(id))throw new Error('Begäran kunde inte bekräftas. Försök bekräfta igen.');
  const latest=await fresh('child',s);
  if(!latest.snapshot.requests.some(r=>r.id===id))throw new Error('Begäran kunde inte läsas tillbaka. Försök bekräfta igen.');
  // A concurrent tab must not lose a newer pending request.
  if(pending(s)?.key===p.key)storage.removeItem(sk);
  return latest;
 })}
 async function save(expected,{id=null,title,price,active,original=null}){return locked(async()=>{
  const s=await fresh('parent',expected),v=offer(title,price);
  if(typeof active!=='boolean')throw new Error('Ogiltig status.');
  if(id!==null){const r=s.snapshot.rewards.find(r=>r.id===id);if(!r)throw new Error('Belöningen hör inte till familjen.');if(original&&(r.title!==original.title||r.price!==original.price||r.active!==original.active))throw new Error('Belöningen har ändrats. Öppna den igen innan du sparar.');}
  const rid=await rpc('aa_set_reward',{p_user_reward:id,p_title:v.title,p_price:v.price,p_active:active});
  if(!UUID.test(rid))throw new Error('Sparandet kunde inte bekräftas. Kontrollera listan innan du skapar igen.');
  return fresh('parent',s);
 })}
 async function decide(expected,id,approve){return locked(async()=>{
  const s=await fresh('parent',expected);
  if(typeof approve!=='boolean'||!s.snapshot.requests.some(r=>r.id===id&&r.status==='pending'))throw new Error('Begäran är redan behandlad eller finns inte.');
  const result=await rpc('aa_decide_reward',{p_request:id,p_approve:approve});
  if(result!==(approve?'approved':'rejected'))throw new Error('Beslutet kunde inte bekräftas.');
  return fresh('parent',s);
 })}
 async function history(expected,offset=0){const s=await fresh('parent',expected);if(!Number.isSafeInteger(offset)||offset<0)throw new Error('Ogiltig sida.');const rows=await rpc('aa_parent_history',{p_offset:offset});if(!Array.isArray(rows))throw new Error('Historiken kunde inte läsas.');return {state:await fresh('parent',s),rows}}
 return {pending,request,save,decide,history};
}
const api={createShop,offer,KEY};if(typeof module==='object'&&module.exports)module.exports=api;else root.AARewardShop=api;
})(typeof globalThis==='object'?globalThis:this);
