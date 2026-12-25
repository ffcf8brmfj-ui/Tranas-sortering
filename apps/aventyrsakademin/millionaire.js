(function(){'use strict';
const E=window.AAMillionaire,$=id=>document.getElementById(id);
const params=new URLSearchParams(location.search),league=params.get('league')==='1';
let profile=Object.hasOwn(E.PROFILES,params.get('profile'))?params.get('profile'):'9',state,pools={},catalog,banks={},storageProfile,cloud=null,paused=false,busy=false;
const fmt=n=>n.toLocaleString('sv-SE'),status=s=>{$('status').textContent=s};
const show=(id,on)=>{$(id).hidden=!on};
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c]);
async function json(url){const res=await fetch(url);if(!res.ok)throw Error('Frågefil saknas');return res.json()}
function save(){try{E.save(localStorage,storageProfile,state);return true}catch{status('Kan inte spara på enheten. Omgången är kvar i minnet; stäng inte sidan.');return false}}
function fillSelect(id,items,selected){$(id).replaceChildren(...items.map(([v,name])=>{const el=document.createElement('option');el.value=v;el.textContent=name;return el}));if(items.some(x=>x[0]===selected))$(id).value=selected}
function setup(){
 paused=true;show('play',false);show('result',false);show('setup',true);show('boardPanel',true);
 const existing=state.round&&!state.round.done;
 fillSelect('profile',league?[['adult',cloud.name]]:Object.entries(E.PROFILES).map(([id,p])=>[id,p.name]),profile);
 const modes=['mixed',...new Set(pools[profile].map(q=>q.subject))];fillSelect('mode',modes.map(m=>[m,E.LABELS[m]]),existing?state.round.mode:$('mode').value);
 $('mode').disabled=!!existing;$('timed').disabled=!!existing;show('timedRow',profile==='adult'&&!existing);
 $('start').textContent=existing?'Fortsätt pågående omgång':'Starta resan';
 const record=state.best[$('mode').value];$('personal').textContent='⭐ '+E.stars(state)+' miljonärstjärnor · Personligt rekord: '+(record?fmt(record.score):'—');
 void board();
}
function selectProfile(p){
 profile=p;storageProfile=league?'league:'+cloud.member:profile;state=E.read(localStorage,storageProfile);if(league){state.earned={...state.earned,...cloud.earned};save()}setup();
}
function render(){
 const r=state.round;if(!r)return setup();
 if(r.done)return result();
 show('setup',false);show('result',false);show('boardPanel',false);show('play',true);
 const q=r.questions[r.index];$('step').textContent='Fråga '+(r.index+1)+' av 15';$('score').textContent=fmt(E.scoreFor(r.correct))+' poäng';$('stars').textContent='⭐ '+E.stars(state);
 $('track').innerHTML=E.STEPS.map((_,i)=>'<span class="'+(i<r.correct?'reached':i===r.index?'current':'')+([4,9,14].includes(i)?' milestone':'')+'"></span>').join('');
 $('ladder').innerHTML=E.STEPS.map((p,i)=>'<li class="'+([4,9,14].includes(i)?'milestone':'')+'">'+(i+1)+' · '+fmt(p)+'</li>').join('');
 $('subject').textContent=E.LABELS[q.subject]+' · '+['','Grund','Medel','Utmanande','Avancerad','Expert'][q.tier];$('prompt').textContent=q.question;
 const last=r.results.at(-1),feedback=r.feedback;
 $('options').replaceChildren(...q.options.map((a,i)=>{const b=document.createElement('button');b.type='button';b.textContent=String.fromCharCode(65+i)+'. '+a;b.disabled=!!feedback||r.excluded.includes(a);if(feedback&&last){if(!feedback.retry&&r.grade!==20&&a===q.answer)b.className='right';if(a===last.selected&&!last.right)b.className='wrong';}b.onclick=()=>act(()=>E.answer(state,a));return b}));
 $('feedback').textContent=feedback?(feedback.retry?'Inte riktigt. Du har en extra chans – försök igen!':feedback.right?(r.grade===20?'Rätt!':'Rätt! '+q.explanation):'Inte riktigt.'):'';
 show('next',!!feedback);$('next').textContent=feedback?.retry?'Försök igen':'Nästa fråga';
 for(const type of E.LINES)$(type).disabled=!!feedback||r.lines.includes(type)||(type==='swap'&&(r.excluded.length>0||r.hint))||(type==='halve'&&q.options.filter(a=>a!==q.answer&&!r.excluded.includes(a)).length<=1);
 $('clue').textContent=r.hint?E.clue(q):'';
 $('extra').textContent=r.grade!==20?(r.extra?'Extra chans kvar':'Extra chans använd'):'';
 $('cashout').disabled=!!feedback?.retry;
 tick();
}
function result(){
 const r=state.round;show('play',false);show('setup',false);show('result',true);show('boardPanel',true);
 $('resultTitle').textContent=r.reason==='win'?'Miljonen är din!':r.reason==='wrong'?'Utmaningen är avslutad':r.reason==='timeout'?'Tiden tog slut':'Du säkrade dina poäng';
 $('resultScore').textContent=fmt(r.score)+' poäng';$('resultDetails').textContent=r.correct+' av 15 klarade · '+r.lines.length+' livlinor · Totalt '+E.stars(state)+' miljonärstjärnor';
 $('review').innerHTML=r.results.map(a=>'<div class="reviewItem"><b>'+esc(a.question)+'</b><p>'+ (a.right?'Rätt: ':'Ditt svar: ')+esc(a.selected)+'</p><p>Facit: '+esc(a.answer)+'</p><p class="muted">'+esc(a.explanation)+'</p></div>').join('')||'<p>Du avslutade innan första svaret.</p>';
 show('submit',league&&!r.submitted);$('cloudStatus').textContent=league?(r.submitted?'Resultatet är sparat i ligan.':'Spara resultatet på ligans separata topplista när du är online.'):'';
 const last=r.results.at(-1);$('lastFeedback').textContent=r.grade!==20&&last?(last.right?'Rätt! ':'Facit: '+last.answer+'. ')+last.explanation:'';
 void board();
}
async function board(){
 const mode=state.round?.done&&!$('result').hidden?state.round.mode:$('mode').value;
 let rows=[];
 if(league){$('boardInfo').textContent='Privat liga · Resultat räknas av servern utifrån inlämnade frågesvar. Lika poäng: färre livlinor; därefter delad placering.';$('boardTitle').textContent='Ligatopplista · '+E.LABELS[mode];try{rows=await cloud.rpc('board',{mode});}catch{$('board').textContent='Ligatopplistan kräver internet.';return}}
 else{$('boardTitle').textContent='Lokala rekord · '+E.LABELS[mode];for(const [id,p] of Object.entries(E.PROFILES)){try{const s=E.read(localStorage,id),rec=s.best[mode];if(rec)rows.push({...rec,name:p.name})}catch{}}}
 // Child and adult results use different question pools: display clearly, not a shared league ranking.
 $('board').innerHTML=E.board(rows).map(r=>'<div class="boardRow"><b>'+r.rank+'</b><span>'+esc(r.name)+'<small>'+r.lines+' livlinor</small></span><strong>'+fmt(r.score)+'</strong></div>').join('')||'<p>Inga resultat ännu.</p>';
}
function act(f){if(busy)return;try{const value=f();if(value===false){status('Livlinan eller åtgärden är inte tillgänglig på den här frågan.');return}status('');save();render();if(!state.round?.done&&!state.round?.feedback)$('prompt').focus()}catch(e){status(e.message||'Kunde inte fortsätta. Omgången har inte nollställts.')}}
function tick(){const r=state?.round;if(!r||r.done||!r.timed||r.feedback||paused){$('timer').textContent='';return}const left=Math.max(0,Math.ceil((r.deadline-Date.now())/1000));$('timer').textContent='⏱ '+left+' s';if(!left){E.expire(state);save();render()}}
$('profile').onchange=()=>{try{selectProfile($('profile').value)}catch(e){status(e.message)}};
$('mode').onchange=()=>setup();
$('start').onclick=()=>act(()=>{paused=false;if(state.round&&!state.round.done){E.expire(state);return}if(league&&state.round?.done&&!state.round.submitted&&!confirm('Föregående resultat har inte sparats i ligan. Starta en ny omgång?'))return false;E.start(profile,$('mode').value,pools[profile],state,Math.random,Date.now(),$('timed').checked)});
$('next').onclick=()=>act(()=>E.next(state));
$('pause').onclick=()=>{paused=true;save();setup();status('Omgången är sparad. Tidspressens klocka fortsätter vid paus.');};
$('cashout').onclick=()=>{if(confirm('Avsluta och säkra dina poäng?'))act(()=>E.cashOut(state))};
$('again').onclick=()=>{if(league&&!state.round.submitted&&!confirm('Resultatet är inte sparat i ligan. Vill du ändå gå vidare?'))return;setup()};
for(const type of E.LINES)$(type).onclick=()=>act(()=>E.lifeline(state,type,pools[profile]));
$('submit').onclick=async()=>{if(busy||!league)return;busy=true;$('submit').disabled=true;try{const r=state.round;const saved=await cloud.rpc('submit',{mode:r.mode,ids:r.questions.map(q=>q.id),answers:r.results.map(a=>({id:a.id,selected:a.selected})),lines:r.lines,reason:r.reason});state.earned={...state.earned,...saved.earned};r.submitted=true;save();result()}catch(e){$('cloudStatus').textContent='Kunde inte spara. Ditt resultat finns kvar – försök igen.'}finally{busy=false;$('submit').disabled=false}};
async function connect(){
 const script=document.createElement('script');script.src='https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.1';
 await new Promise((ok,no)=>{script.onload=ok;script.onerror=no;document.head.append(script)});
 const client=window.supabase.createClient('https://llxsqbvbrocjexrdxhqk.supabase.co','sb_publishable_EZo68_Ix-mScmb9iwcqlHg_qDuxDoHv',{auth:{storageKey:'aventyrsakademin-league-auth-v1',persistSession:true,autoRefreshToken:true,detectSessionInUrl:false}});
 const {data,error}=await client.auth.getUser();if(error||!data?.user?.is_anonymous)throw Error('Logga in i Mästarligan först.');
 const uid=data.user.id;async function call(action,payload){const {data:s}=await client.auth.getSession();if(s?.session?.user?.id!==uid)throw Error('Spelarkontot ändrades.');const {data,error}=await client.rpc('aa_millionaire',{p_action:action,p_payload:payload});if(error)throw error;return data}
 const identity=await call('identity',{});return {member:identity.member,name:identity.name,earned:identity.earned,rpc:call};
}
async function init(){
 try{
  $('back').href=league?'./?mode=adult&league=1':profile==='adult'?'./?mode=adult':'./';
  const [cat,a,c]=await Promise.all([json('./millionaire-catalog-v1.json?rev=2.55'),json('./adult-question-bank-v1.json?rev=2.51'),json('./question-bank-teacher-review-v1.json?rev=2.46')]);
  if(typeof AAQualityRevision!=='undefined'){AAQualityRevision.applyCatalog(cat);AAQualityRevision.applyBank(a,true);AAQualityRevision.applyBank(c,false)}
  if(typeof AAClosing260!=='undefined')AAClosing260.apply(cat);catalog=cat;for(const [id,p] of Object.entries(E.PROFILES))pools[id]=E.buildPool(cat,p.grade===20?a:c,p.grade);
  if(league){profile='adult';cloud=await connect()}
  selectProfile(profile);if(state.round&&!state.round.done){paused=false;E.expire(state);save();render()}else if(state.round?.done&&league&&!state.round.submitted)result();
  status('');
 }catch(e){status('Kunde inte öppna Kunskapsmiljonären: '+(e.message||'kontrollera nätet och försök igen.'))}
}
setInterval(tick,250);if('serviceWorker'in navigator)navigator.serviceWorker.register('./sw.js').catch(()=>{});void init();
})();
