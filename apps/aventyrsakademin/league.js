/* Private Mästarligan. No wallet session, no use of solo progress. */
(function(root){'use strict';
const AUTH='aventyrsakademin-league-auth-v1', PREFIX='aventyrsakademin-league-draft-v1:', KEY='sb_publishable_EZo68_Ix-mScmb9iwcqlHg_qDuxDoHv',URL='https://llxsqbvbrocjexrdxhqk.supabase.co';
const code=()=>Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>b.toString(16).padStart(2,'0')).join('');
const normalize=v=>String(v||'').trim().toLowerCase().replace(/[-\s]/g,'');
const valid=v=>/^[a-f0-9]{32}$/.test(v);
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c]);
const canonical=v=>v===null||typeof v!=='object'?JSON.stringify(v):Array.isArray(v)?'['+v.map(canonical).join(',')+']':'{'+Object.keys(v).sort().map(k=>JSON.stringify(k)+':'+canonical(v[k])).join(',')+'}';
const initial=()=>({active:'adult',subject:'matte',profiles:{adult:{stars:0,total:0,correct:0,subjects:{},progress:{}}},leagueReceipts:[]});
function wrap(s){if(!s||s.error)throw s?.error||new Error('Servern svarade inte');return s.data}
function receipt(data,level,practice,diagnostic=[]){if(!Array.isArray(practice)||practice.length!==6||![0,5].includes(diagnostic.length)||[...practice,...diagnostic].some(a=>!a||typeof a.id!=='string'||typeof a.selected!=='string'))throw new Error('Nivån saknar fullständiga svar.');data.leagueReceipts=data.leagueReceipts||[];if(!data.leagueReceipts.some(x=>x.level===level))data.leagueReceipts.push({level,answers:[...practice,...diagnostic]})}
function createSync({storage,rpc,onStatus=()=>{},onBoard=()=>{},onConflict=()=>{},timer=setTimeout,cancel=clearTimeout}){
 let member=null,revision=0,staged=null,dirty=false,flight=null,handle=null,conflict=false;
 const key=()=>PREFIX+member;
 function read(){try{return JSON.parse(storage.getItem(key())||'null')}catch{return null}}
 function persist(){try{storage.setItem(key(),JSON.stringify({revision,state:staged,dirty}));return true}catch{onStatus('Lokalt minne fullt – försök synka direkt.');return false}}
 function open(snap){member=snap.member.id;revision=snap.revision;const old=read(),remote=Object.keys(snap.state||{}).length?snap.state:initial();
  if(old?.dirty&&old.revision===revision){staged=old.state;dirty=true;onStatus('Osynkade framsteg återställda.');schedule();}
  else if(old?.dirty&&canonical(old.state)!==canonical(remote)) {staged=old.state;dirty=true;conflict=true;onConflict();onStatus('En annan enhet har sparat nyare framsteg.');}
  else{staged=remote;dirty=false;persist();onStatus('Synkat');}onBoard(snap.board);return JSON.parse(JSON.stringify(staged))}
 function schedule(){if(handle!==null)cancel(handle);handle=timer(()=>{handle=null;void flush()},700)}
 function stage(state){if(!member||conflict)return;staged=JSON.parse(JSON.stringify(state));dirty=true;persist();onStatus('Sparar…');schedule()}
 async function flush(){if(handle!==null){cancel(handle);handle=null}if(!member||conflict)return false;if(flight)return flight;
  flight=(async()=>{try{while(dirty&&!conflict){const sent=staged;const result=await rpc('save',{revision,state:sent});if(result.conflict){conflict=true;onConflict();onStatus('En annan enhet har sparat nyare framsteg.');return false}if(result.member?.id!==member)throw new Error('Spelarkontot har ändrats');revision=result.revision;dirty=staged!==sent;persist();onBoard(result.board)}onStatus('Synkat');return true}catch(e){onStatus('Inte synkat – dina väntande framsteg sparas på denna enhet. Försök igen online.');return false}})().finally(()=>{flight=null});return flight}
 async function refresh(){if(!(await flush()))return;try{const snap=await rpc('snapshot',{});if(snap.member?.id!==member)throw Error('Fel spelare');if(snap.revision!==revision){conflict=true;onConflict();onStatus('Nyare framsteg från en annan enhet.');return;}onBoard(snap.board)}catch{onStatus('Kunde inte uppdatera ligan.')}}
 // Discard only the unsynced draft after explicit confirmation; server scores are never reset.
 async function useServer(){const snap=await rpc('snapshot',{});if(snap.member?.id!==member)throw Error('Fel spelare');if(dirty){storage.setItem(key()+':backup',JSON.stringify({revision,state:staged}));}revision=snap.revision;staged=Object.keys(snap.state||{}).length?snap.state:initial();dirty=false;conflict=false;persist();return snap}
 return {open,stage,flush,refresh,useServer,isConflict:()=>conflict,isDirty:()=>dirty};
}
function mount({loadSdk,start,storage,document,window}){
 const $=id=>document.getElementById(id);let client=null,busy=false,sync=null,member=null,board=[],view='stars',activeUid=null;
 const status=s=>{$('leagueStatus').textContent=s};
 function lockGame(on){$('leagueGame').classList.toggle('hidden',on);$('reset').classList.add('hidden')}
 function conflict(){lockGame(true);$('leagueConflict').classList.remove('hidden')}
 function draw(rows){board=rows||[];if(!member)return;const metric=r=>view==='stars'||view==='weekly'?r[view]:r.subjects?.[view]||0;const sorted=[...board].sort((a,b)=>metric(b)-metric(a)||a.name.localeCompare(b.name,'sv'));let rank=0,previous=null;$('leagueBoard').innerHTML=sorted.map((r,i)=>{const n=metric(r);if(n!==previous){rank=i+1;previous=n}return `<div class="league-line"><b>${rank<=3?['🥇','🥈','🥉'][rank-1]:rank+'.'}</b><span>${esc(r.avatar)} ${esc(r.name)}${r.id===member.id?' (du)':''}<small>${r.levels}/100 nivåer</small></span><strong>⭐ ${n}</strong></div>`}).join('')||'<p>Ingen spelare ännu.</p>';const own=board.find(r=>r.id===member.id);$('leagueOwnStars').textContent='⭐ '+(own?.stars||0)+' ligastjärnor'}
 async function getClient(){if(!client){const sdk=await loadSdk();client=sdk.createClient(URL,KEY,{auth:{storageKey:AUTH,persistSession:true,autoRefreshToken:true,detectSessionInUrl:false}})}return client}
 async function session(create=false){const c=await getClient();let s=wrap(await c.auth.getSession())?.session;if(!s&&create)s=wrap(await c.auth.signInAnonymously())?.session;if(!s)return null;const u=wrap(await c.auth.getUser())?.user;if(!u?.is_anonymous||u.id!==s.user.id)throw Error('Separat spelarsession krävs');activeUid=u.id;return u}
 async function rpc(action,payload){const c=await getClient();const s=wrap(await c.auth.getSession())?.session;if(!activeUid||s?.user?.id!==activeUid)throw Error('Spelarsessionen ändrades');return wrap(await c.rpc('aa_league',{p_action:action,p_payload:payload||{}}))}
 function activate(s){member=s.member;$('leagueSignup').classList.add('hidden');$('leagueAccount').classList.remove('hidden');$('leagueName').textContent=s.group+' · '+member.avatar+' '+member.name;$('leagueInvite').classList.toggle('hidden',!member.owner);sync=createSync({storage,rpc,onStatus:status,onBoard:draw,onConflict:conflict});const state=sync.open(s);lockGame(sync.isConflict());start(state,member,sync);if(sync.isConflict())lockGame(true);}
 async function guarded(fn){if(busy)return;busy=true;for(const b of document.querySelectorAll('[data-league-action]'))b.disabled=true;try{await fn()}catch(e){status(e?.code==='23505'?'Namnet används redan i ligan. Välj ett annat.':e?.code==='42501'?'Koden eller spelarsessionen är inte giltig.':e?.code==='22023'?'Kontrollera namn, kod och inmatning.':('Kunde inte slutföra. Försök igen när internet fungerar.'))}finally{busy=false;for(const b of document.querySelectorAll('[data-league-action]'))b.disabled=false}}
 async function enter(which){await guarded(async()=>{await session(true);const existing=await rpc('snapshot',{});if(existing.member){activate(existing);try{const cached=JSON.parse(storage.getItem('aventyrsakademin-league-new-code-v1')||'null');if(cached?.uid===activeUid)showCodes(cached.secret,cached.invite)}catch{}return}let p={};if(which==='connect'){p.secret=normalize($('leaguePersonal').value);if(!valid(p.secret)){status('Ange din personliga spelkod (32 tecken).');return}}
 else{p.name=$('leaguePlayer').value.trim();p.avatar=$('leagueAvatar').value;p.group=$('leagueGroup').value.trim();p.invite=which==='create'?code():normalize($('leagueJoin').value);p.secret=code();if(!p.name||!valid(p.invite)){status('Ange namn och giltig inbjudan.');return}if(which==='create'&&!p.group){status('Ange ett namn på ligan.');return}
 // Preserve generated credentials if the network response is lost, before submission.
 const saved=JSON.stringify({uid:activeUid,secret:p.secret,invite:which==='create'?p.invite:null});try{storage.setItem('aventyrsakademin-league-new-code-v1',saved)}catch{status('Kan inte spara spelkoden lokalt.');return}showCodes(p.secret,which==='create'?p.invite:null);}
 const s=await rpc(which,p);if(!s.member)throw Error('Ingen profil');$('leaguePersonal').value='';$('leagueJoin').value='';activate(s);showCodes(p.secret,which==='create'?p.invite:null);if(which==='connect')try{storage.setItem('aventyrsakademin-league-new-code-v1',JSON.stringify({uid:activeUid,secret:p.secret,invite:null}))}catch{};})}
 function showCodes(secret,invite){$('leagueCodes').classList.remove('hidden');$('leagueCodeSecret').textContent=secret||'—';$('leagueCodeInvite').textContent=invite||'—';$('leagueCodeInfo').textContent='Spara din personliga kod privat. Dela endast inbjudningskoden med deltagarna.'}
 $('leagueCreate').onclick=()=>enter('create');$('leagueJoinBtn').onclick=()=>enter('join');$('leagueConnect').onclick=()=>enter('connect');
 $('leagueFilter').onchange=()=>{view=$('leagueFilter').value;draw(board)};$('leagueRefresh').onclick=()=>guarded(()=>sync?.refresh());
 $('leagueInvite').onclick=()=>guarded(async()=>{if(!confirm('Skapa en ny inbjudningskod? Den gamla slutar fungera, befintliga spelare påverkas inte.'))return;const invite=code();await rpc('invite',{invite});let saved={};try{saved=JSON.parse(storage.getItem('aventyrsakademin-league-new-code-v1')||'{}');storage.setItem('aventyrsakademin-league-new-code-v1',JSON.stringify({uid:activeUid,secret:saved.uid===activeUid?saved.secret:null,invite}))}catch{}showCodes(saved.uid===activeUid?saved.secret:null,invite);status('Ny inbjudningskod skapad.');});
 $('leagueConflictLoad').onclick=()=>guarded(async()=>{if(!confirm('Hämta molnversionen? Osynkade lokala framsteg arkiveras på denna enhet, men läggs inte ihop automatiskt.'))return;await sync.useServer();window.location.reload()});
 $('leagueLogout').onclick=()=>guarded(async()=>{if(sync&&!(await sync.flush())&&!confirm('Framstegen är inte synkade. Logga ut ändå? Den lokala kopian bevaras på denna enhet.'))return;wrap(await client.auth.signOut({scope:'local'}));storage.removeItem('aventyrsakademin-league-new-code-v1');window.location.reload()});
 $('leagueHideCodes').onclick=()=>{$('leagueCodes').classList.add('hidden')};
 for(const event of ['online','focus','pageshow'])window.addEventListener(event,()=>{if(sync)void sync.refresh()});window.addEventListener('pagehide',()=>{if(sync)void sync.flush()});
 window.setInterval(()=>{if(sync&&!document.hidden)void sync.refresh()},45000);lockGame(true);
 void guarded(async()=>{const u=await session(false);if(!u){status('Välj skapa liga, gå med eller anslut din befintliga spelare.');return}const s=await rpc('snapshot',{});if(s.member){activate(s);try{const saved=JSON.parse(storage.getItem('aventyrsakademin-league-new-code-v1')||'null');if(saved?.uid===activeUid&&saved.secret)showCodes(saved.secret,saved.invite)}catch{}}else status('Välj skapa liga, gå med eller anslut din befintliga spelare.');});
 return {receipt};
}
const api={AUTH,PREFIX,initial,receipt,createSync,mount,normalize,valid};if(typeof module==='object'&&module.exports)module.exports=api;else root.AALeague=api;
})(typeof globalThis==='object'?globalThis:this);
