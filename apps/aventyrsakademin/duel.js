/* Uses the existing private league session. No signup, no independent auth or progress. */
(function(){'use strict';
const AUTH='aventyrsakademin-league-auth-v1', PROJECT='https://llxsqbvbrocjexrdxhqk.supabase.co', KEY='sb_publishable_EZo68_Ix-mScmb9iwcqlHg_qDuxDoHv';
const $=id=>document.getElementById(id);
const el=(tag,text='',cls='')=>{const e=document.createElement(tag);e.textContent=text;if(cls)e.className=cls;return e};
const clear=id=>$(id).replaceChildren();
function button(text,fn,disabled=false,cls='btn'){const e=el('button',text,cls);e.type='button';e.disabled=disabled;e.onclick=fn;return e}
function date(value){const d=new Date(value);return Number.isFinite(d.getTime())?d.toLocaleString('sv-SE',{dateStyle:'short',timeStyle:'short'}):'—'}
const states={invited:'Inbjudan',active:'Pågår',complete:'Avslutad',expired:'Tiden gick ut',declined:'Avböjd',cancelled:'Avbruten'};
let controller=null,client=null,activeUid=null,initializing=false,stopped=false;
function localUid(){try{return JSON.parse(localStorage.getItem(AUTH)||'null')?.user?.id||null}catch{return null}}
function row(label,sub,right){const r=el('div','','row'),a=el('div');a.append(el('strong',label),el('p',sub,'muted'));r.append(a);if(right)r.append(right);return r}
function stat(label,value){const e=el('div','','stat');e.append(el('strong',String(value)),el('span',label));return e}
async function showMatch(id){if(await controller.refresh(id))$('matchPanel').scrollIntoView?.({behavior:'smooth',block:'start'})}
async function invitePlayer(id){if(await controller.invite(id))$('matchPanel').scrollIntoView?.({behavior:'smooth',block:'start'})}
function describe(m,member){if(m.state==='complete')return m.winner===member?'Vinst':'Förlust';if(m.state==='cancelled'&&m.reason==='pool_exhausted')return 'Frågepoolen tog slut';return states[m.state]||'Duell'}
function render(view){
 const {state:s,busy,needsRefresh,error,closed}=view;const locked=busy||needsRefresh||closed||navigator.onLine===false;
 $('refresh').disabled=busy||closed;
 $('status').textContent=closed?error:busy?'Synkar med servern…':error||(navigator.onLine===false?'Offline. Anslut till internet för att spela.':s?'Synkat '+date(s.server_time):'Ansluter…');
 if(!s){$('dashboard').hidden=true;$('account').textContent=closed?'Ingen giltig ligasession. Gå tillbaka till Mästarligan.':'Ansluter till din liga…';return}
 $('dashboard').hidden=false;$('account').textContent=s.group+' · '+s.me.avatar+' '+s.me.name;
 clear('stats');$('stats').append(stat('Division',s.me.division),stat('Rating',s.me.rating),stat('Vinster',s.me.wins+' / '+s.me.played));
 clear('matches');clear('history');clear('opponents');clear('board');
 const open=s.matches.filter(m=>m.open);
 for(const m of s.matches){
  const label=m.other_avatar+' '+m.other_name;
  const details=m.open?(m.state==='invited'?(m.incoming?'Inkommande':'Skickad')+' · '+date(m.deadline):'Pågår · '+date(m.deadline)):(describe(m,s.member)+' · '+date(m.closed_at));
  $(m.open?'matches':'history').append(row(label,details,button(m.open?'Öppna':'Visa',()=>showMatch(m.id),busy||closed)));
 }
 if(!open.length)$('matches').append(el('p','Inga aktiva dueller eller inbjudningar.','muted'));
 if(!s.matches.some(m=>!m.open))$('history').append(el('p','Inga tidigare dueller ännu.','muted'));
 for(const person of s.board){
  const me=person.id===s.member;
  $('board').append(row(person.place+'. '+person.avatar+' '+person.name+(me?' (du)':''),person.division+' · '+person.wins+' vinster av '+person.played,el('strong',String(person.rating))));
  if(me)continue;
  const pending=open.find(m=>m.other_id===person.id);
  $('opponents').append(row(person.avatar+' '+person.name,person.division+' · '+person.rating+(person.busy?' · spelar duell':''),button(pending?'Öppna':'Utmana',()=>pending?void showMatch(pending.id):void invitePlayer(person.id),locked||(!pending&&(person.busy||s.me.busy)),pending?'btn':'btn primary')));
 }
 if(s.board.length===1)$('opponents').append(el('p','Bjud in fler vuxna till Mästarligan för att kunna utmana dem.','muted'));
 const m=s.match;$('matchPanel').hidden=!m;clear('matchInfo');clear('matchBody');if(!m)return;
 $('matchTitle').textContent=m.other.avatar+' '+m.other.name+' · '+describe(m,s.member);
 const info=$('matchInfo'),body=$('matchBody');
 if(m.state==='invited'){
  info.append(el('p','Giltig till '+date(m.deadline),'muted'));
  body.append(el('p',m.incoming?'Du har blivit utmanad!':'Du väntar på att motståndaren ska acceptera.'));
  const actions=el('div','','stack');
  if(m.incoming){actions.append(button('Acceptera',()=>void controller.act('accept'),locked||s.me.busy,'btn primary'),button('Avböj',()=>void controller.act('decline'),locked))}
  else actions.append(button('Dra tillbaka inbjudan',()=>void controller.act('cancel'),locked));
  body.append(actions);
 }else if(m.state==='active'){
  info.append(el('p','Spela klart senast '+date(m.deadline),'muted'),el('p','Du har svarat på '+Math.min(m.my_answered,10)+'/10 · Motståndaren '+Math.min(m.their_answered,10)+'/10','muted'));
  if(m.scores)info.append(el('p','Ordinarie frågor: '+m.scores.mine+' – '+m.scores.theirs+' · Utslag','good'));
  if(m.question){const q=m.question;body.append(el('p',(q.position<=10?'Fråga '+q.position+' av 10':'Utslagsfråga '+(q.position-10))+' · '+AADuel.SUBJECTS[q.subject]+' · Svårighet '+q.tier+'/5','muted'),el('p',q.prompt,'question'));
   for(const option of q.options)body.append(button(option,()=>void controller.answer(option),locked,'answer'));
   body.append(el('p','Ditt svar låses. Facit visas först när duellen är avslutad.','muted'));
  }else body.append(el('p','Dina svar är sparade. Vänta på motståndaren och synka för nästa fråga eller resultat.'));
 }else if(m.state==='complete'){
  const win=m.winner===s.member;body.append(el('h3',win?'🏆 Du vann!':'Bra kämpat!',win?'good':''));
  if(m.scores)body.append(el('p','Ordinarie frågor: '+m.scores.mine+' – '+m.scores.theirs));
  if(m.rating){const change=m.rating.after-m.rating.before;body.append(el('p','Rating: '+m.rating.before+' → '+m.rating.after+' ('+(change>=0?'+':'')+change+')',change>=0?'good':'warn'));}
  const details=el('details');details.append(el('summary','Facit och förklaringar'));
  for(const q of m.results){const item=el('div','','result');item.append(el('strong',String(q.position)+'. '+q.prompt),el('p','Rätt svar: '+q.answer,'good'),el('p','Du: '+q.mine+(q.my_correct?' ✓':' ✗')),el('p',m.other.name+': '+q.theirs+(q.their_correct?' ✓':' ✗')),el('p',q.explanation,'muted'));details.append(item)}body.append(details);
 }else body.append(el('p',m.reason==='pool_exhausted'?'Alla tillgängliga utslagsfrågor är använda. Duellen avbröts utan vinnare.':'Duellen är avslutad utan ratingändring.','muted'));
}
function unwrap(x){if(!x||x.error)throw x?.error||Error('Servern svarade inte');return x.data}
function sessionError(){const e=Error('Spelarkontot ändrades');e.code='session_changed';return e}
async function rpc(action,payload){
 const session=unwrap(await client.auth.getSession())?.session;
 if(stopped||!activeUid||localUid()!==activeUid||session?.user?.id!==activeUid||session.user.is_anonymous!==true)throw sessionError();
 return unwrap(await client.rpc('aa_duel',{p_action:action,p_payload:payload}));
}
async function start(){
 if(initializing||stopped)return;initializing=true;$('refresh').disabled=true;
 try{
  if(!localUid()){stopped=true;$('account').textContent='Logga in i Mästarligan för att spela dueller.';$('status').textContent='Ingen liga är kopplad på den här enheten.';return}
  if(!window.supabase?.createClient){await new Promise((resolve,reject)=>{const script=document.createElement('script');script.src='https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.1';script.onload=resolve;script.onerror=reject;document.head.append(script)})}
  client=window.supabase.createClient(PROJECT,KEY,{auth:{storageKey:AUTH,persistSession:true,autoRefreshToken:true,detectSessionInUrl:false}});
  const user=unwrap(await client.auth.getUser())?.user;
  if(!user?.is_anonymous||user.id!==localUid())throw sessionError();
  activeUid=user.id;controller=AADuel.createController({rpc,onChange:render});await controller.refresh();
 }catch(e){if(e?.code==='session_changed'){stopped=true;$('status').textContent='Spelarkontot ändrades. Öppna Mästarligan igen.'}else $('status').textContent='Kunde inte ansluta. Kontrollera internet och tryck på Synka dueller.'}
 finally{initializing=false;$('refresh').disabled=stopped||!!controller?.view().closed}
}
$('refresh').onclick=()=>controller?void controller.refresh():void start();
function sync(){if(stopped)return;if(activeUid&&localUid()!==activeUid){stopped=true;controller?.destroy();return}if(controller&&!document.hidden)void controller.refresh()}
for(const event of ['focus','online','pageshow','storage'])window.addEventListener(event,sync);
window.addEventListener('offline',()=>{if(controller)render(controller.view())});
document.addEventListener('visibilitychange',sync);window.setInterval(sync,30000);
if('serviceWorker'in navigator)window.addEventListener('load',()=>navigator.serviceWorker.register('./sw.js').catch(()=>{}));
void start();
})();
