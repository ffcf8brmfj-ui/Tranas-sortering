/* Weekly league challenge; no local progression, wallet or solo storage. */
(function(root){'use strict';
const LABELS={matte:'Matematik',logik:'Logik',engelska:'Engelska',allmanbildning:'Allmänbildning',geografi:'Geografi',historia:'Historia',fysik:'Fysik',kemi:'Kemi',biologi:'Biologi',samhallskunskap:'Samhällskunskap'};
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c]);
const integer=(n,min,max)=>Number.isInteger(n)&&n>=min&&n<=max;
const text=(v,max=4000)=>typeof v==='string'&&v.length>0&&v.length<=max;
function validBoard(rows){
 return Array.isArray(rows)&&rows.length<=30&&new Set(rows.map(r=>r?.id)).size===rows.length&&rows.every(r=>r&&text(r.id,64)&&text(r.name,28)&&text(r.avatar,16)&&typeof r.started==='boolean'&&integer(r.answered,0,10)&&(!r.started?r.answered===0:true)&&(r.score===null?r.answered<10:integer(r.score,0,10)&&r.started&&r.answered===10));
}
function validState(s,id){
 if(!s||s.member!==id||!/^\d{4}-\d{2}-\d{2}$/.test(s.week||'')||!Number.isFinite(Date.parse(s.ends_at))||typeof s.started!=='boolean'||typeof s.expired!=='boolean'||typeof s.stale!=='boolean'||!integer(s.answered,0,10)||!integer(s.score,0,s.answered)||!validBoard(s.board)||!validBoard(s.previous_board))return false;
 if(!s.started&&(s.answered!==0||s.score!==0))return false;
 if(s.started&&s.answered<10){const q=s.question;if(!q||!text(q.id,100)||!Object.hasOwn(LABELS,q.subject)||!text(q.prompt)||!Array.isArray(q.options)||q.options.length!==4||new Set(q.options).size!==4||!q.options.every(x=>text(x)))return false;}
 else if(s.question!==null)return false;
 if(s.answered>0){const l=s.last;if(!l||!text(l.id,100)||typeof l.correct!=='boolean'||!text(l.answer)||!text(l.explanation)||!text(l.prompt)||!Object.hasOwn(LABELS,l.subject))return false;}
 else if(s.last!==null)return false;
 return true;
}
function ranked(rows){
 let previous=null,rank=0;
 return rows.filter(r=>r.score!==null).sort((a,b)=>b.score-a.score||a.name.localeCompare(b.name,'sv')).map((r,i)=>{if(r.score!==previous){rank=i+1;previous=r.score}return {...r,rank}});
}
function createController({rpc,member,onChange=()=>{}}){
 let state=null,open=false,feedback=false,busy=false,blocked=false,error='',destroyed=false;
 const view=()=>({state,open,feedback,busy,blocked,error});
 function emit(){if(!destroyed)onChange(view())}
 async function request(action,payload={}){
  if(busy||destroyed)return false;
  busy=true;error='';emit();
  const prior=state;
  try{
   const next=await rpc(action,{member,...payload});
   if(destroyed)return false;
   if(!validState(next,member))throw Error('Ogiltigt serversvar');
   state=next;blocked=false;
   if(next.expired||prior&&prior.week!==next.week){open=false;feedback=false;error=action==='answer'?'En ny vecka har börjat. Ditt gamla svar registrerades inte i den nya utmaningen.':'En ny vecka har börjat. En ny utmaning är redo.';}
   else if(action==='answer'){
    if(next.stale){feedback=false;error='Frågan hade redan besvarats. Vi hämtade ditt sparade resultat.';}
    else if(prior&&next.answered===prior.answered+1&&next.last?.id===prior.question?.id)feedback=true;
    else{feedback=false;error='Utmaningen uppdaterades från servern.'}
   }else if(action==='start'){open=next.started&&next.answered<10;feedback=false}
   else if(prior&&prior.answered!==next.answered){feedback=false;if(next.answered===10)open=false}
   return true;
  }catch{if(!destroyed){blocked=true;error=action==='answer'?'Svaret kunde inte bekräftas. Uppdatera för att se om det sparades.':'Kunde inte hämta utmaningen. Försök igen online.'}return false}
  finally{busy=false;emit()}
 }
 function refresh(){return request('status')}
 function begin(){if(!state||blocked||busy||destroyed)return false;if(state.started){open=state.answered<10;feedback=false;emit();return true}return request('start',{week:state.week});}
 function answer(index){
  if(!state||!open||feedback||blocked||busy||destroyed||!state.question||!integer(index,0,3))return false;
  return request('answer',{week:state.week,index:state.answered,question:state.question.id,selected:state.question.options[index]});
 }
 function next(){if(!feedback||busy||blocked)return;feedback=false;if(state?.answered===10)open=false;emit()}
 function pause(){if(busy)return;open=false;feedback=false;emit()}
 function destroy(){destroyed=true;state=null;open=false;feedback=false;}
 return {refresh,begin,answer,next,pause,destroy,view};
}
function mount({rpc,member,document,onCompleted=()=>{}}){
 let completedKey=null;
 const $=id=>document.getElementById(id);
 const control=createController({rpc,member:member.id,onChange:draw});
 const date=week=>new Date(week+'T12:00:00Z').toLocaleDateString('sv-SE',{day:'numeric',month:'short',timeZone:'Europe/Stockholm'});
 const boardHTML=(rows,prev=false)=>{
  const complete=ranked(rows),remaining=prev?[]:rows.filter(r=>r.score===null);
  return complete.map(r=>'<div class="weekly-line"><b>'+(r.rank===1?'🥇':r.rank===2?'🥈':r.rank===3?'🥉':r.rank+'.')+'</b><span>'+esc(r.avatar)+' '+esc(r.name)+(r.id===member.id?' (du)':'')+'</span><strong>'+r.score+'/10</strong></div>').concat(remaining.map(r=>'<div class="weekly-line"><span>'+esc(r.avatar)+' '+esc(r.name)+(r.id===member.id?' (du)':'')+'</span><small>'+(r.started?'Påbörjad · '+r.answered+'/10':'Inte startat')+'</small></div>')).join('')||'<p class="muted">Inga färdiga resultat ännu.</p>';
 };
 function draw(v){
  const s=v.state; $('weeklyCard').classList.remove('hidden');
  $('weeklyStatus').textContent=v.error||(v.busy?'Ansluter…':s?.answered===10?'Snyggt jobbat! Veckans resultat är sparat.':s?.started?'Dina svar sparas efter varje fråga.':'En fråga från varje ämne. En omgång per person.');
  $('weeklyRefresh').disabled=v.busy;
  $('weeklyStart').disabled=v.busy||v.blocked||!s||s.answered===10;
  $('weeklyStart').classList.toggle('hidden',v.open);
  $('weeklyStart').textContent=s?.answered===10?'Veckans utmaning är klar':s?.started?'Fortsätt utmaningen':'Starta veckans utmaning';
  $('weeklyQuiz').classList.toggle('hidden',!v.open);
  $('weeklyPause').disabled=v.busy;
  $('weeklyNext').disabled=v.busy||v.blocked;
  if(!s){$('weeklyPeriod').textContent='';$('weeklySummary').textContent='';$('weeklyBoard').innerHTML='';$('weeklyPrevious').innerHTML='';return}
  if(s.answered===10&&completedKey!==s.week+':'+s.score){completedKey=s.week+':'+s.score;onCompleted()}
  $('weeklyPeriod').textContent=date(s.week)+' – '+new Date(Date.parse(s.ends_at)-1000).toLocaleDateString('sv-SE',{day:'numeric',month:'short',timeZone:'Europe/Stockholm'})+' · ny omgång på måndag';
  $('weeklySummary').textContent=s.answered===10?s.score+'/10 rätt · klart':s.started?s.answered+'/10 besvarade · '+s.score+' rätt':'10 frågor · max 10 poäng';
  $('weeklyBar').style.width=(s.answered*10)+'%';
  $('weeklyBoard').innerHTML=boardHTML(s.board);
  $('weeklyPrevious').innerHTML=boardHTML(s.previous_board,true);
  $('weeklyPreviousDetails').classList.toggle('hidden',!s.previous_board.some(r=>r.score!==null));
  $('weeklyFeedback').classList.toggle('hidden',!v.feedback);
  $('weeklyNext').classList.toggle('hidden',!v.feedback);
  $('weeklyNext').textContent=s.answered===10?'Visa slutresultat':'Nästa fråga';
  if(v.feedback&&s.last){
   $('weeklySubject').textContent=LABELS[s.last.subject]+' · fråga '+s.answered+' av 10';
   $('weeklyQuestion').textContent=s.last.prompt;
   $('weeklyFeedback').textContent=(s.last.correct?'Rätt! ':'Inte riktigt. Rätt svar: '+s.last.answer+'. ')+s.last.explanation;
   $('weeklyAnswers').innerHTML='';
  }else if(s.question){
   $('weeklySubject').textContent=LABELS[s.question.subject]+' · fråga '+(s.answered+1)+' av 10';
   $('weeklyQuestion').textContent=s.question.prompt;
   $('weeklyAnswers').innerHTML=s.question.options.map((o,i)=>'<button type="button" class="weekly-answer" data-weekly-answer="'+i+'" '+(v.busy||v.blocked?'disabled':'')+'>'+esc(o)+'</button>').join('');
   for(const b of document.querySelectorAll('[data-weekly-answer]'))b.onclick=()=>void control.answer(Number(b.dataset.weeklyAnswer));
  }else{$('weeklySubject').textContent='';$('weeklyQuestion').textContent='';$('weeklyAnswers').innerHTML=''}
 }
 $('weeklyStart').onclick=()=>void control.begin();$('weeklyRefresh').onclick=()=>void control.refresh();$('weeklyNext').onclick=()=>control.next();$('weeklyPause').onclick=()=>control.pause();
 void control.refresh();
 return control;
}
const api={LABELS,validState,ranked,createController,mount};if(typeof module==='object'&&module.exports)module.exports=api;else root.AAWeeklyChallenge=api;
})(typeof globalThis==='object'?globalThis:this);
