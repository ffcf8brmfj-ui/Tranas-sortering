/* Cooperative family game. No locally credited results and no new authentication storage. */
(function(){'use strict';
const PROJECT='https://llxsqbvbrocjexrdxhqk.supabase.co',KEY='sb_publishable_EZo68_Ix-mScmb9iwcqlHg_qDuxDoHv';
const url=new URL(location.href),league=url.searchParams.get('league')==='1',parent=url.searchParams.get('parent')==='1',profile=url.searchParams.get('profile'),grades={'9':3,'11':5,'12':6};
const AUTH=league?'aventyrsakademin-league-auth-v1':'aventyrsakademin-wallet-auth-v1';
const subjects={matte:'Matematik',svenska:'Svenska',engelska:'Engelska',geografi:'Geografi',historia:'Historia',religion:'Religion',biologi:'Biologi',fysik:'Fysik',kemi:'Kemi',samhallskunskap:'Samhällskunskap',allmanbildning:'Allmänbildning',logik:'Logik',tyska:'Tyska',franska:'Franska'};
const $=id=>document.getElementById(id),make=(tag,text='',cls='')=>{const e=document.createElement(tag);e.textContent=text;if(cls)e.className=cls;return e};
const btn=(text,action,cls='')=>{const e=make('button',text,cls);e.type='button';e.onclick=action;return e};
let client=null,uid=null,state=null,busy=false,uncertain=false,stopped=false,serial=0;
$('back').href=league?'./?mode=adult&league=1#leagueGameWorld':parent?'./spargris-konto.html#parent':'./#gameWorld';
$('back').textContent=parent?'← Föräldrakontot':'← Spelvärlden';
function storedUid(){try{return JSON.parse(localStorage.getItem(AUTH)||'null')?.user?.id||null}catch{return null}}
function validSession(){return uid&&storedUid()===uid}
function locked(){return busy||uncertain||stopped||!navigator.onLine}
function setStatus(text){$('status').textContent=text}
function clearPrivate(text){
 serial++;stopped=true;state=null;busy=false;uncertain=false;uid=null;
 $('dashboard').hidden=true;$('joinPanel').hidden=true;$('loginLinks').hidden=false;$('account').textContent='Logga in för att delta';
 for(const id of ['question','history','adults','reward','badges','inviteCode','contribution','points','goal','goalMessage','period'])$(id).replaceChildren();
 $('inviteCode').hidden=true;$('code').value='';$('rewardInput').value='';$('goalInput').value='100';$('bonusInput').checked=false;setStatus(text);controls();
}
function controls(){
 for(const id of ['dashboard','joinPanel'])for(const x of $(id).querySelectorAll('button,input'))x.disabled=locked();
 $('refresh').disabled=busy||!navigator.onLine;
 if(state?.configured&&!state.enabled)$('invite').disabled=true;
}
function badges(w,host){host.replaceChildren();if(!w)return;const labels=[[100,'🏆 Målet nått'],...(w.bonus?[[150,'🥉 150 %'],[200,'🥈 200 %'],[300,'🥇 300 %']]:[])];for(const [percent,label] of labels)if(w.points*100>=w.goal*percent)host.append(make('span',label,'trophy'))}
function rewardView(w,host){host.replaceChildren();host.hidden=!w?.reward;if(!w?.reward)return;host.append(make('strong','Familjens aktivitet'),make('p',w.reward),make('p',w.points<w.goal?'När målet är nått':w.celebrated?'Firad tillsammans!':'Målet nått! Dags att fira tillsammans.','muted'));
 if(state.role==='parent'&&w.points>=w.goal&&!w.celebrated)host.append(btn('Markera som firad',()=>void call('celebrate',{week:w.week})));
}
function render(){
 if(!state)return;
 const s=state;
 $('account').textContent=s.connected?(s.role==='child'?'Årskurs '+s.grade+' · '+(s.label||'Äventyrare'):s.role==='parent'?'Förälder · vuxenfrågor':(s.label||'Vuxen')+' · vuxenfrågor'):'Anslut som vuxen';
 $('loginLinks').hidden=true;$('joinPanel').hidden=s.connected||s.role!=='adult';$('dashboard').hidden=!s.connected;
 $('settingsPanel').hidden=s.role!=='parent';$('weekPanel').hidden=!s.week;
 $('historyPanel').hidden=!s.configured;$('playPanel').hidden=!s.configured||!s.enabled||!s.week;
 if(s.connected&&!s.configured){setStatus(s.role==='parent'?'Välj ett mål och aktivera spelet.':'Föräldern behöver aktivera Familjeuppdraget.');}
 if(s.configured&&!s.enabled)setStatus('Familjeuppdraget är pausat.');
 if(s.week){
  const w=s.week,progress=Math.floor(Math.min(100,w.points*100/w.goal));
  $('period').textContent='Veckan som börjar '+w.week+' · svensk tid';
  $('points').textContent=String(w.points);$('goal').textContent='/ '+w.goal+' rätt';
  $('progress').setAttribute('aria-valuenow',String(progress));$('bar').style.width=progress+'%';
  $('goalMessage').textContent=w.points>=w.goal?'Målet är nått! Fortsätt gärna bidra.':(w.goal-w.points)+' rätt kvar tillsammans.';
  badges(w,$('badges'));rewardView(w,$('reward'));$('contribution').textContent='Ditt eget bidrag denna vecka: '+s.my_points+' rätt.';
 }
 const body=$('question');body.replaceChildren();$('next').hidden=!!s.question;$('next').textContent=s.feedback?'Nästa fråga':'Spela en fråga';
 if(s.question){const q=s.question;body.append(make('p',subjects[q.subject]||q.subject,'muted'),make('p',q.prompt,'questionText'));for(const option of q.options)body.append(btn(option,()=>void call('answer',{token:q.token,selected:option}),'answer'))}
 else if(s.feedback){const q=s.feedback,fb=make('div','','feedback'+(q.correct?'':' incorrect'));fb.append(make('strong',q.correct?'Rätt! +1 familjepoäng':'Bra försök!',''+(q.correct?'good':'warning')),make('p',q.prompt),make('p','Rätt svar: '+q.answer),make('p',q.explanation));body.append(fb)}
 else body.append(make('p','Varje bidrag räknas. Spela när det passar dig.'));
 $('manage').hidden=!s.configured;
 if(s.role==='parent'){
  $('formHint').textContent=s.configured?'Detta gäller nästa aktiva vecka. Veckan som redan startat ändras inte.':'Välj tillsammans hur mycket ni vill lära er. Barnens individuella poäng visas inte för andra.';
  $('goalInput').value=s.settings?.goal??100;$('rewardInput').value=s.settings?.reward??'';$('bonusInput').checked=!!s.settings?.bonus;
  $('saveSettings').textContent=s.configured?'Spara mål för kommande veckor':'Aktivera familjeuppdraget';
  $('pause').textContent=s.enabled?'Pausa Familjeuppdraget':'Återuppta Familjeuppdraget';
  $('adults').replaceChildren();for(const a of s.adults||[]){const row=make('div','','row');row.append(make('div',a.name),btn('Återkalla',()=>{if(confirm('Ta bort den vuxnes tillgång till Familjeuppdraget? Tidigare gemensamma poäng bevaras.'))void call('revoke',{member:a.member})}));$('adults').append(row)}
 }
 $('inviteCode').hidden=!s.invite_code;$('inviteCode').textContent=s.invite_code?'Kod: '+s.invite_code+' (gäller 24 timmar)':'';
 $('history').replaceChildren();
 for(const w of s.history||[]){const row=make('div','','row'),box=make('div');box.append(make('strong','Veckan '+w.week),make('p',w.points+' / '+w.goal+' rätt','muted'));const b=make('div','','badges');badges(w,b);box.append(b);if(w.reward){const r=make('div','','reward');rewardView(w,r);box.append(r)}row.append(box);$('history').append(row)}
 if(!s.history?.length)$('history').append(make('p','Tidigare veckor och troféer visas här när ni har spelat.','muted'));
 controls();
}
function expected(s){
 if(league)return s.role==='adult';
 if(parent)return s.role==='parent';
 if(profile)return s.role==='child'&&s.grade===grades[profile];
 return ['child','parent'].includes(s.role);
}
function accept(s){
 if(!s||typeof s.connected!=='boolean'||!expected(s)){clearPrivate('Den valda spelprofilen är inte kopplad till det här kontot. Gå tillbaka och välj rätt konto.');return false}
 state=s;uncertain=false;setStatus(s.connected?'Synkat med familjen.':'Ange familjens inbjudningskod.');render();return true;
}
async function call(action,payload={}){
 if(!client||!validSession()){clearPrivate('Inloggningen har ändrats. Öppna spelet igen via rätt konto.');return}
 if(busy||stopped||!navigator.onLine||(uncertain&&action!=='status'))return;
 const mark=serial,before=uid;busy=true;setStatus('Synkar med servern…');controls();
 try{
  const {data,error}=await client.rpc('aa_family_mission',{p_action:action,p_payload:payload});
  if(mark!==serial||before!==storedUid())return;
  if(error){
   if(error.code==='42501'&&['status','answer','next'].includes(action)){clearPrivate('Ingen giltig familje- eller ligakoppling. Kontrollera ditt konto.');return}
   if(['22023','22P02','42501','23514','23505'].includes(error.code)){setStatus(action==='join'?'Koden kunde inte användas. Be föräldern om en ny.':'Åtgärden nekades. Synka för aktuellt läge.');uncertain=true;return}
   throw error;
  }
  accept(data);
 }catch(e){if(mark===serial){uncertain=true;setStatus('Ingen säker bekräftelse från servern. Synka innan du fortsätter.');}}
 finally{if(mark===serial){busy=false;if(before!==storedUid())clearPrivate('Kontot har ändrats.');else controls()}}
}
async function init(){
 if(busy)return;stopped=false;uncertain=false;state=null;$('dashboard').hidden=true;$('joinPanel').hidden=true;
 if(!storedUid()){clearPrivate('Koppla din barnprofil eller logga in med rätt konto.');return}
 if(!window.supabase?.createClient||!navigator.onLine){clearPrivate('Anslut till internet och tryck Synka.');return}
 const mark=++serial,first=storedUid();busy=true;controls();
 try{
  client=client||window.supabase.createClient(PROJECT,KEY,{auth:{storageKey:AUTH,persistSession:true,autoRefreshToken:true,detectSessionInUrl:false}});
  const session=await client.auth.getSession(), user=await client.auth.getUser();
  if(mark!==serial)return;
  if(session.error||user.error||user.data?.user?.id!==first||session.data?.session?.user?.id!==first||storedUid()!==first){clearPrivate('Inloggningen kunde inte verifieras.');return}
  uid=first;busy=false;await call('status');
 }catch(e){if(mark===serial)clearPrivate('Kunde inte verifiera kontot. Prova att synka igen.')}
 finally{if(mark===serial){busy=false;controls()}}
}
$('refresh').onclick=()=>void (stopped||!validSession()?init():call('status'));
$('next').onclick=()=>void call('next');
$('joinForm').onsubmit=e=>{e.preventDefault();const code=$('code').value.trim();$('code').value='';void call('join',{code})};
$('settingsForm').onsubmit=e=>{e.preventDefault();if(!e.target.reportValidity())return;void call('configure',{goal:Number($('goalInput').value),reward:$('rewardInput').value,bonus:$('bonusInput').checked})};
$('pause').onclick=()=>void call(state?.enabled?'pause':'resume');
$('invite').onclick=()=>void call('invite');
window.addEventListener('storage',e=>{if(e.key===AUTH&&uid&&storedUid()!==uid)clearPrivate('Kontot ändrades på en annan flik. Synka med rätt konto.')});
window.addEventListener('offline',()=>{uncertain=true;setStatus('Offline. Anslut och synka innan du fortsätter.');controls()});
window.addEventListener('online',()=>{setStatus('Ansluten. Synka innan du fortsätter.');controls()});
window.addEventListener('pageshow',e=>{if(e.persisted){clearPrivate('Synka för att kontrollera aktuell inloggning.');void init()}});
void init();
})();
