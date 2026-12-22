/* Personal achievements. Local evidence is never used for league awards. */
(function(root){'use strict';
const int=(v,min,max)=>Number.isInteger(v)&&v>=min&&v<=max;
const object=v=>v&&typeof v==='object'&&!Array.isArray(v);
const checkpoint=(i,n)=>(i+1)%5===0||i===n-1;
function ensure(profile){if(!object(profile.achievements)||profile.achievements.version!==1)profile.achievements={version:1,diagnoses:{},days:[]};const a=profile.achievements;if(!object(a.diagnoses))a.diagnoses={};if(!Array.isArray(a.days))a.days=[];return a}
function known(d){return object(d)&&typeof d.blockId==='string'&&d.total===5&&int(d.correct,0,5)&&d.passed===(d.correct>=4)}
function recordDiagnostic(profile,d){
 if(!known(d))return false;
 const a=ensure(profile),id=d.blockId,prior=Object.hasOwn(a.diagnoses,id)?a.diagnoses[id]:null;
 if(!int(prior?.best,0,5)){Object.defineProperty(a.diagnoses,id,{value:{best:d.correct,improved:false},enumerable:true,writable:true,configurable:true});return true}
 if(d.correct>prior.best){prior.best=d.correct;prior.improved=true;return true}return false;
}
function dateKey(now){const parts=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date(now));return ['year','month','day'].map(t=>parts.find(p=>p.type===t)?.value).join('-')}
function days(a){return [...new Set((Array.isArray(a?.days)?a.days:[]).filter(d=>typeof d==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(d)))].slice(0,7)}
function recordRepeat(profile,summary,now=Date.now()){if(!int(summary?.answered,1,8)||!int(summary?.correct,0,summary.answered)||!Number.isFinite(now))return false;const a=ensure(profile),old=days(a),day=dateKey(now);if(old.length>=7||old.includes(day))return false;a.days=[...old,day];return true}
function localStats(profile,bank,grade){
 const a=profile?.achievements?.version===1?profile.achievements:null;
 let levels=0,diagnoses=0,perfect=0,improved=0,subjects=0,completedSubjects=0,totalSubjects=0,bestDiagnostic=null;
 for(const [sid,s] of Object.entries(bank?.subjects||{})){
  const blocks=(s.blocks||[]).filter(b=>b.grade===grade);if(!blocks.length)continue;totalSubjects++;
  const p=profile?.progress?.[sid]||{},completed=new Set(Array.isArray(p.completed)?p.completed:[]);let done=0;
  blocks.forEach((b,i)=>{
   const clear=completed.has(b.id)||(int(p.blockIndex,0,blocks.length)&&i<p.blockIndex);
   if(clear){done++;levels++}
   if(!checkpoint(i,blocks.length))return;
   if(clear)diagnoses++;
   const stored=Object.hasOwn(a?.diagnoses||{},b.id)?a.diagnoses[b.id]:null,last=p.lastDiagnostic;
   let best=int(stored?.best,0,5)?stored.best:null;
   if(known(last)&&last.blockId===b.id)best=Math.max(best??0,last.correct);
   if(best!==null)bestDiagnostic=Math.max(bestDiagnostic??0,best);
   if(clear&&best===5)perfect++;
   if(best!==null&&stored?.improved===true)improved++;
  });
  if(done>0)subjects++;if(done===blocks.length)completedSubjects++;
 }
 return {levels,diagnoses,perfect,improved,subjects,completedSubjects,totalSubjects,bestDiagnostic,repeatDays:days(a).length};
}
function validLeague(s,member){
 return object(s)&&s.member===member&&int(s.levels,0,100)&&int(s.diagnoses,0,24)&&s.diagnoses<=s.levels&&int(s.perfect,0,s.diagnoses)&&
 int(s.totalSubjects,1,10)&&int(s.subjects,0,s.totalSubjects)&&int(s.completedSubjects,0,s.subjects)&&
 (s.diagnoses===0?s.bestCheckpoint===null:int(s.bestCheckpoint,4,11))&&
 int(s.weeklyCompleted,0,100000)&&int(s.weeklyImproved,0,Math.max(0,s.weeklyCompleted-1))&&(s.weeklyCompleted===0?s.weeklyBest===null:int(s.weeklyBest,0,10));
}
function badges(s,league=false){
 const b=(id,emoji,title,description,value,target)=>({id,emoji,title,description,value:Math.min(value,target),target,earned:target>0&&value>=target});
 const list=[
 b('first','🎓','Kunskapsjägaren','Klara din första diagnos',s.diagnoses,1),
 b('perfect','🎯','Fullträffen',league?'11 av 11 på en checkpoint (övning + diagnos)':'5 av 5 på en godkänd diagnos',s.perfect,1),
 b('ten','🏅','Diagnosmästaren','Klara 10 olika diagnoser',s.diagnoses,10),
 b('subject','📚','Ämnesmästaren','Klara ett helt ämne',s.completedSubjects,1),
 b('breadth','🌍','Allvetaren','Klara minst en nivå i 5 ämnen',s.subjects,5),
 b('improved','📈','Rekordbrytaren',league?'Slå ditt tidigare bästa veckoutmaningsresultat':'Förbättra ditt bästa resultat på samma diagnos',league?s.weeklyImproved:s.improved,1),
 b('perfection','💎','Perfektionisten',league?'11 av 11 på 3 olika checkpoints':'5 av 5 på 3 olika diagnoser',s.perfect,3),
 b('all','🏆','Akademimästaren','Klara alla tillgängliga ämnen',s.completedSubjects,s.totalSubjects)
 ];
 if(league)list.push(b('weekly','👑','Veckomästaren','Få 10 av 10 i en slutförd veckoutmaning',s.weeklyBest??0,10));
 else list.push(b('repeat','🧠','Minnesmästaren','Slutför repetition under 3 olika dagar',s.repeatDays,3),b('repeat7','🌱','Kunskapsodlaren','Slutför repetition under 7 olika dagar',s.repeatDays,7));
 return list;
}
const frac=(n,d)=>n===null?'–':n+'/'+d;
function render(s,league=false){
 const list=badges(s,league),earned=list.filter(b=>b.earned).length;
 const metrics=league?[['Bästa checkpoint',frac(s.bestCheckpoint,11)],['Bästa veckoutmaning',frac(s.weeklyBest,10)],['Godkända diagnoser',s.diagnoses]]:[['Bästa dokumenterade diagnos',frac(s.bestDiagnostic,5)],['Godkända diagnoser',s.diagnoses],['Repetitionsdagar',s.repeatDays===7?'7+':s.repeatDays]];
 const html='<p class="achievement-caption">'+(league?'Serververifierade resultat från dina godkända liganivåer och slutförda veckoutmaningar. Repetition räknas inte som verifierad ligaprestation.':'Dina egna resultat på den här enheten. Fullpoäng och förbättringar bygger på bevarade diagnosresultat; repetitionsdagar räknas från version 2.45.')+'</p>'+
 '<div class="achievement-records">'+metrics.map(([label,value])=>'<div><strong>'+value+'</strong><span>'+label+'</span></div>').join('')+'</div>'+
 '<div class="achievement-grid">'+list.map(b=>'<article class="achievement-item '+(b.earned?'earned':'locked')+'"><div class="achievement-icon" aria-hidden="true">'+(b.earned?b.emoji:'🔒')+'</div><div><h4>'+b.title+'</h4><p>'+b.description+'</p><div class="achievement-track" aria-hidden="true"><span style="width:'+Math.round(b.target?100*b.value/b.target:0)+'%"></span></div><small>'+(b.earned?'Upplåst':b.value+'/'+b.target)+'</small></div></article>').join('')+'</div><p class="achievement-caption">Märken ger inga extra stjärnor eller XP.</p>';
 return {count:earned+'/'+list.length,html};
}
function draw(document,prefix,s,league=false){const view=render(s,league);document.getElementById(prefix+'Count').textContent=view.count;document.getElementById(prefix+'Content').innerHTML=view.html}
function mountLeague({document,member,rpc}){
 const status=document.getElementById('leagueAchievementStatus'),count=document.getElementById('leagueAchievementCount'),content=document.getElementById('leagueAchievementContent');
 let closed=false,flight=null,pending=false,last=null;
 count.textContent='–';content.innerHTML='';status.textContent='Hämtar verifierade resultat…';
 async function refresh(){
  if(closed)return false;
  if(flight){pending=true;return flight}
  flight=(async()=>{let ok=false;do{pending=false;try{const value=await rpc(member);if(closed)return false;if(!validLeague(value,member))throw Error('Fel spelarresultat');last=value;draw(document,'leagueAchievement',value,true);status.textContent='Verifierat av servern';ok=true}catch{if(closed)return false;status.textContent=last?'Visar senast bekräftade resultat. Synka igen online.':'Kunde inte hämta märken. Synka igen online.';ok=false}}while(pending&&!closed);return ok})().finally(()=>{flight=null});return flight
 }
 void refresh();return {refresh,destroy(){closed=true;count.textContent='–';content.innerHTML='';status.textContent=''}};
}
const api={recordDiagnostic,recordRepeat,localStats,validLeague,badges,render,draw,mountLeague};if(typeof module==='object'&&module.exports)module.exports=api;else root.AAAchievements=api;
})(typeof globalThis==='object'?globalThis:this);
