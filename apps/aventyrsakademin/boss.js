(function(){'use strict';
const B=window.AABoss,M=window.AAMillionaire,$=id=>document.getElementById(id);
const profile=new URLSearchParams(location.search).get('profile'),valid=Object.hasOwn(B.PROFILES,profile);
let state=null,pool=null,raw=null,blocked=false;
const show=(id,on=true)=>{$(id).hidden=!on},clear=id=>{$(id).replaceChildren()},txt=(id,value)=>{$(id).textContent=value};
function el(tag,cls,label){const e=document.createElement(tag);if(cls)e.className=cls;if(label!==undefined)e.textContent=label;return e}
function button(label,cls,action,disabled=false){const e=el('button',cls,label);e.type='button';e.disabled=disabled;e.onclick=action;return e}
function status(message='',sync=false){txt('status',message);show('sync',sync)}
function freeze(message){blocked=true;status(message,true);document.querySelectorAll('#map button,#battle button').forEach(e=>e.disabled=true)}
function transact(change){
 if(blocked||!state)return;let next;
 try{if(localStorage.getItem(B.key(profile))!==raw){freeze('En annan flik har sparat en nyare kamp. Hämta den innan du fortsätter.');return}
 next=JSON.parse(JSON.stringify(state));change(next);B.validate(next,profile);
 }catch(e){status(e.message);return}
 try{const serialized=JSON.stringify(next);if(localStorage.getItem(B.key(profile))!==raw){freeze('En annan flik har sparat en nyare kamp.');return}localStorage.setItem(B.key(profile),serialized);raw=serialized;state=next;status();render();if(state.active)$('actionTitle').focus({preventScroll:true})}catch(e){freeze('Kampen kunde inte sparas. Dina tidigare sparade framsteg är kvar. Hämta sparläget och försök igen.')}
}
function render(){
 show('map',!state.active);show('battle',!!state.active);
 if(!state.active){
  clear('bossList');txt('trophyCount','🏆 '+Object.keys(state.trophies).length+' av '+B.BOSSES.length);
  for(const boss of B.BOSSES){const available=B.unlocked(state,boss.id),t=state.trophies[boss.id],card=el('article','boss-card'+(available?'':' locked')),art=el('div','portrait '+boss.id);art.setAttribute('aria-hidden','true');card.append(art);const body=el('div','card-body');body.append(el('h3','',boss.name),el('p','',t?(t.master?'🏅 Mästartrofé':'🏆 Segertrofé')+' · '+t.wins+' seger'+(t.wins===1?'':'ar'):available?'Tre faser':'🔒 Besegra föregående boss'));body.append(button(t?'Spela igen':available?'Utmana':'Låst','',()=>transact(s=>B.start(s,boss.id,pool)),!available||!pool||blocked));card.append(body);$('bossList').append(card)}return;
 }
 const a=state.active,boss=B.BOSSES.find(b=>b.id===a.boss),[name,tier,weak]=B.phase(a),q=a.selected===null?null:a.offers[a.selected],done=a.stage==='won',feedback=a.stage==='feedback'||done;
 $('portrait').className='portrait '+boss.id;txt('bossName',boss.name);txt('phaseLabel','Fas '+(a.phase+1)+' av 3 · '+name);$('life').max=B.maxHp(a);$('life').value=a.hp;txt('lifeLabel','Energi: '+a.hp+' / '+B.maxHp(a));txt('stepLabel',done?'Bossen är besegrad!':'Fråga '+Math.min(5,a.step+(feedback?0:1))+' av 5 · Svårighet '+tier+'/5');clear('phaseDots');for(let i=0;i<3;i++)$('phaseDots').append(el('span',i<a.phase||done?'complete':i===a.phase?'current':''));
 clear('attacks');clear('answers');clear('feedback');txt('prompt','');show('feedback',feedback);show('next',feedback);show('scratchLabel',a.stage==='question'&&['matte','logik'].includes(q.subject));$('scratch').value='';
 if(a.stage==='offer'){txt('actionTitle','Välj attack');txt('prompt','Välj ett ämne. Träffa bossens svaghet för extra skada.');a.offers.forEach((v,i)=>{const w=weak.includes(v.subject),btn=button('', 'attack'+(w?' weak':''),()=>transact(s=>B.choose(s,i,a.turn)),blocked);btn.append(el('span','',M.LABELS[v.subject]||v.subject),el('small','',B.damage(tier,w)+' skada'+(w?' · Svaghet':'')));$('attacks').append(btn)})}
 else{txt('actionTitle',done?'Seger!':feedback?(a.feedback.right?'Snygg attack!':'Nytt försök väntar'):(M.LABELS[q.subject]||q.subject));txt('prompt',q.question);for(const option of q.options){const cls='answer'+(feedback&&option===q.answer?' right':feedback&&option===a.feedback.selected?' wrong':'');$('answers').append(button(option,cls,()=>transact(s=>B.answer(s,option,a.turn)),feedback||blocked))}
 if(feedback){const f=a.feedback;const box=$('feedback');box.append(el('strong','',f.right?'Rätt! −'+f.hit+' energi':'Inte riktigt den här gången'),el('p','','Rätt svar: '+q.answer),el('p','',q.explanation));if(done){box.append(el('strong','','🏆 '+boss.name+' besegrad!'),el('p','',!a.wrong&&!a.retries?'🏅 Du vann en mästartrofé!':'Du vann en segertrofé. Du kan spela igen för att vinna mästartrofén.'));$('next').textContent='Till bosskartan';$('next').onclick=()=>transact(B.leave)}
 else{const retry=a.step===5&&a.hp>0; if(retry)box.append(el('p','','Den här fasen får ett nytt försök. Tidigare avklarade faser är kvar.'));$('next').textContent=a.hp===0?'Nästa fas':retry?'Försök fasen igen':'Nästa attack';$('next').onclick=()=>transact(s=>B.advance(s,pool,a.turn));$('next').disabled=!pool||blocked}}}
 $('leave').textContent=done?'Till bosskartan':'Avsluta kamp';$('leave').disabled=blocked;$('leave').onclick=()=>{if(done||confirm('Avsluta kampen? Redan vunna troféer behålls.'))transact(B.leave)};if(done)$('next').disabled=blocked;
}
function sync(){try{const next=localStorage.getItem(B.key(profile));state=B.read(next,profile);raw=next;blocked=false;status(pool?'':'Frågebanken är inte tillgänglig. Ladda om sidan när du har anslutning.');render()}catch(e){blocked=true;status('Sparläget kunde inte läsas. Inget har skrivits över. Hämta sparläget igen eller kontakta den som sköter appen.',true);show('map',false);show('battle',false)}}
async function loadPool(){const grade=B.PROFILES[profile].grade,fetchJson=async url=>{const r=await fetch(url);if(!r.ok)throw Error('http '+r.status);return r.json()};try{const [catalog,bank]=await Promise.all([fetchJson('./millionaire-catalog-v1.json?rev=2.55'),fetchJson(grade===20?'./adult-question-bank-v1.json?rev=2.51':'./question-bank-teacher-review-v1.json?rev=2.46')]);if(typeof AAQualityRevision!=='undefined'){AAQualityRevision.applyCatalog(catalog);AAQualityRevision.applyBank(bank,grade===20)}if(typeof AAClosing260!=='undefined')AAClosing260.apply(catalog);pool=B.preparePool(M.buildPool(catalog,bank,grade),profile);if(state&&!blocked){status();render()}}catch(e){if(!blocked)status('Frågebanken kunde inte laddas. En pågående fråga kan besvaras, men nya frågor kräver att banken laddas. Ladda om när du har anslutning.')}}
if(!valid){show('profiles');for(const [id,p] of Object.entries(B.PROFILES)){const a=el('a','profile-choice',p.name+(p.grade===20?' 20+':' · Åk '+p.grade));a.href='./boss.html?profile='+id;$('profileList').append(a)}return}
txt('profileLabel',B.PROFILES[profile].name);$('back').href=profile==='adult'?'./?mode=adult#gameWorld':'./#gameWorld';$('pause').href=$('back').href;
$('sync').onclick=sync;window.addEventListener('storage',e=>{if(e.key===B.key(profile)||e.key===null)freeze('Sparläget ändrades i en annan flik. Hämta det innan du fortsätter.')});
sync();loadPool();
if('serviceWorker' in navigator)navigator.serviceWorker.register('./sw.js').catch(()=>{});
})();
