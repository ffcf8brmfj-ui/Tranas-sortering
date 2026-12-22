/* Read-only, minimised learning summary. No questions, answers, tokens or history leave the device. */
(function(root){'use strict';
const catalog=typeof module==='object'&&module.exports?require('./learning-catalog.js'):root.AALearningCatalog;
const REV='2.36', LIMIT=1000000;
const esc=v=>String(v??'').replace(/[&<>"']/g,ch=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[ch]);
const int=(v,max=LIMIT)=>Number.isSafeInteger(v)&&v>=0?Math.min(v,max):0;
const ok=(v,min,max)=>Number.isSafeInteger(v)&&v>=min&&v<=max;
const tally=a=>[a.length,a.filter(x=>x.ok===true).length];
function summary(profile,grade,bank,knowledge,repetition,now=Date.now()){
 const schema=catalog?.[grade];if(!schema||!profile||!bank)return null;
 const stats=repetition?.(profile,grade,now)||{due:0,tracked:0};
 return [int(profile.stars),10*int(profile.correct),int(stats.due,10000),int(stats.tracked,10000),schema.map(([sid,,count,topics])=>{
  const blocks=(bank.subjects[sid]?.blocks||[]).filter(b=>b.grade===grade);
  if(blocks.length!==count)throw new Error('Sammanfattningens frågebanksrevision stämmer inte');
  const p=profile.progress?.[sid]||{},tot=profile.subjects?.[sid]||{},done=blocks.map((b,i)=>i<int(p.blockIndex)||Array.isArray(p.completed)&&p.completed.includes(b.id)),passed=done.filter((d,i)=>d&&((i+1)%5===0||i===count-1)).length;
  const last=p.lastDiagnostic,li=blocks.findIndex(b=>b.id===last?.blockId),lastValid=li>=0&&((li+1)%5===0||li===count-1)&&last?.total===5&&ok(last.correct,0,5);
  const recent=(Array.isArray(p.history)?p.history:[]).filter(x=>typeof x?.ok==='boolean'&&Number.isFinite(x.at)&&x.at>0&&x.at<=now).sort((a,b)=>a.at-b.at).slice(-20);
  const a=recent.slice(-10),b=recent.slice(0,Math.max(0,recent.length-10));
  const map=new Map((knowledge(sid,grade,p)||[]).map(t=>[t.topic,t]));
  return [done.filter(Boolean).length,passed,int(tot.total),Math.min(int(tot.correct),int(tot.total)),lastValid?last.correct:-1,lastValid?li+1:0,...tally(a),...tally(b),topics.map(topic=>{const t=map.get(topic);if(!t||!t.count)return [0,0,0];return [int(t.count,8),Math.min(int(t.right,8),int(t.count,8)),({review:1,learning:2,stable:3})[t.state]||2]})];
 })];
}
function valid(s,grade){
 const schema=catalog?.[grade];if(!schema||!Array.isArray(s)||s.length!==5||!ok(s[0],0,LIMIT)||!ok(s[1],0,LIMIT*10)||!ok(s[2],0,10000)||!ok(s[3],s[2],10000)||!Array.isArray(s[4])||s[4].length!==schema.length)return false;
 return s[4].every((r,i)=>{
  const [,,n,topics]=schema[i];return Array.isArray(r)&&r.length===11&&ok(r[0],0,n)&&ok(r[1],0,Math.min(r[0],Math.ceil(n/5)))&&ok(r[2],0,LIMIT)&&ok(r[3],0,r[2])&&ok(r[4],-1,5)&&ok(r[5],0,n)&&(r[4]===-1?r[5]===0:r[5]>0&&(r[5]%5===0||r[5]===n))&&ok(r[6],0,10)&&ok(r[7],0,r[6])&&ok(r[8],0,10)&&ok(r[9],0,r[8])&&Array.isArray(r[10])&&r[10].length===topics.length&&r[10].every(t=>Array.isArray(t)&&t.length===3&&ok(t[0],0,8)&&ok(t[1],0,t[0])&&ok(t[2],t[0]?1:0,t[0]?3:0));
 });
}
function render(s,grade){
 if(!valid(s,grade))return '<p>Ingen läsbar sammanfattning ännu.</p>';
 const rows=s[4],schema=catalog[grade],sum=(idx)=>rows.reduce((n,r)=>n+r[idx],0),levels=schema.reduce((n,x)=>n+x[2],0),pct=Math.round(sum(0)/levels*100);
 const needs=[],stable=[];
 rows.forEach((r,i)=>r[10].forEach((t,j)=>{if(t[2]===1)needs.push([schema[i][1],schema[i][3][j],t[0],t[1]]);if(t[2]===3)stable.push([schema[i][1],schema[i][3][j]])}));
 needs.sort((a,b)=>a[3]/a[2]-b[3]/b[2]||b[2]-a[2]);
 const tip=s[2]>0?'Börja med dagens repetition.':needs.length?'Öva vidare på '+needs[0][1]+' ('+needs[0][0]+').':sum(2)?'Fortsätt med nästa nivå i valt ämne.':'Börja med några frågor i ett ämne.';
 return '<div class="learn-metrics"><div><b>'+sum(0)+'/'+levels+'</b><small>Nivåer klara</small></div><div><b>'+sum(1)+'</b><small>Godkända diagnoser</small></div><div><b>'+s[2]+'</b><small>Redo att repetera</small></div><div><b>'+sum(3)+'/'+sum(2)+'</b><small>Rätt i ordinarie träning</small></div></div><progress class="learn-bar" max="100" value="'+pct+'" aria-label="Nivåframsteg">'+pct+'%</progress><p class="learn-muted">⭐ '+s[0]+' lärandestjärnor · '+s[1]+' XP · '+s[3]+' frågor i repetitionsschemat. Spargrisen är separat.</p><div class="learn-tip"><strong>Nästa steg</strong><p>'+esc(tip)+'</p>'+(needs.length?'<p>Prioritera: '+needs.slice(0,3).map(t=>esc(t[0]+': '+t[1])).join(' · ')+'</p>':'')+(stable.length?'<p>Stabila svar: '+stable.slice(0,3).map(t=>esc(t[0]+': '+t[1])).join(' · ')+'</p>':'')+'</div><p class="learn-muted">Kunskapsområden bygger på upp till åtta färska svar per område. Få svar är osäkert underlag; detta är inte ett skolbetyg.</p>'+rows.map((r,i)=>{
  const [,label,n,topics]=schema[i];const learned=r[10].filter(t=>t[0]>0).length;
  return '<details class="learn-subject"><summary><strong>'+esc(label)+'</strong><span>'+r[0]+'/'+n+' nivåer · '+r[1]+' diagnoser</span></summary><progress class="learn-bar" max="'+n+'" value="'+r[0]+'" aria-label="Nivåframsteg"></progress><p>'+(!r[2]?'Inga ordinarie svar ännu.':r[3]+'/'+r[2]+' rätt i ordinarie frågor.')+(r[4]>=0?' Senaste diagnos (nivå '+r[5]+'): '+r[4]+'/5 – '+(r[4]>=4?'godkänd':'träna igen')+'.':' Ingen sparad diagnosbedömning.')+'</p>'+(r[6]?'<p>Senaste '+r[6]+' tidsatta svar: '+r[7]+'/'+r[6]+'. '+(r[6]===10&&r[8]===10?'Föregående 10: '+r[9]+'/10. Skillnad '+(r[7]-r[9]>0?'+':'')+(r[7]-r[9])*10+' procentenheter (olika frågor, ingen betygsmätning).':'För lite statistik för jämförelse.')+'</p>':'')+'<p class="learn-muted">'+learned+'/'+topics.length+' områden med färska svar</p>'+r[10].map((t,j)=>'<div class="learn-topic"><span>'+esc(topics[j])+'</span><span class="learn-state s'+t[2]+'">'+(['Ingen färsk statistik','Öva igen','På väg','Stabila svar'][t[2]])+(t[0]?' · '+t[1]+'/'+t[0]:'')+'</span></div>').join('')+'</details>';
 }).join('');
}
function createUpload({getSummary,authUid,onStatus=()=>{}}){
 let lastAt=0,lastUid=null,busy=false;
 return async(client,b)=>{
  if(busy||!b||authUid()!==b.uid)return;
  // Bound to the verified child identity; never send the active UI profile by mistake.
  if(b.uid===lastUid&&Date.now()-lastAt<30000)return;
  busy=true;
  try{
   const enabled=await client.rpc('aa_learning_child_enabled',{p_profile:b.profile.id});
   if(authUid()!==b.uid)return;
   if(enabled.error||typeof enabled.data!=='boolean')throw Error('learning sharing');
   if(!enabled.data){lastUid=b.uid;lastAt=Date.now();onStatus('disabled',b.profile.local_key);return}
   const s=getSummary(b.profile.local_key,b.profile.grade);if(!valid(s,b.profile.grade)||authUid()!==b.uid)return;
   const r=await client.rpc('aa_learning_upload',{p_profile:b.profile.id,p_revision:REV,p_summary:s});
   if(authUid()!==b.uid)return;if(r.error||!['stored','disabled'].includes(r.data))throw Error('learning upload');
   lastUid=b.uid;lastAt=Date.now();onStatus(r.data,b.profile.local_key);
  }catch{if(authUid()===b.uid)onStatus('unavailable',b.profile.local_key);}finally{busy=false;}

 };
}
const api={REV,summary,valid,render,createUpload,catalog};
if(typeof module==='object'&&module.exports)module.exports=api;else root.AALearningOverview=api;
})(typeof globalThis==='object'?globalThis:this);
