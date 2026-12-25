/* Standalone knowledge-game engine. No access to existing profiles or wallets. */
(function(root){'use strict';
const STEPS=[100,250,600,1200,2500,5000,9000,15000,25000,45000,80000,140000,250000,500000,1000000];
const TIERS=[1,1,1,2,2,3,3,3,3,4,4,4,5,5,5];
const MILESTONES={5:1,10:2,15:3}, LINES=['halve','hint','swap'];
const KEY='aventyrsakademin-millionaire-v1:';
const LABELS={mixed:'Blandade ämnen',matte:'Matematik',logik:'Logik',svenska:'Svenska',engelska:'Engelska',geografi:'Geografi',historia:'Historia',religion:'Religion',biologi:'Biologi',fysik:'Fysik',kemi:'Kemi',samhallskunskap:'Samhällskunskap',allmanbildning:'Allmänbildning',franska:'Franska',tyska:'Tyska'};
const PROFILES={9:{grade:3,name:'🦊 Äventyraren'},11:{grade:5,name:'🐉 Upptäckaren'},12:{grade:6,name:'🦉 Forskaren'},adult:{grade:20,name:'👑 Mästaren'}};
const shuffle=(xs,rng=Math.random)=>{const a=[...xs];for(let i=a.length-1;i>0;i--){const j=Math.floor(rng()*(i+1));[a[i],a[j]]=[a[j],a[i]]}return a};
const empty=()=>({version:1,earned:{},best:{},seen:{},round:null});
const tierFor=n=>TIERS[n];
const scoreFor=n=>STEPS[n-1]||0;
function failScore(n){return scoreFor(n>=10?10:n>=5?5:0)}
function buildPool(cat,bank,grade){
 const src=new Map(), profile=cat.profiles[String(grade)];
 if(!profile)throw Error('Profil saknas');
 for(const [sid,s] of Object.entries(bank.subjects))for(const b of s.blocks)if(b.grade===grade)for(const q of [...b.practiceQuestions,...b.diagnostic.questions,...(b.practiceAlternatives||[])])src.set(q.id,{...q,subject:sid,topic:q.topic||b.title});
 for(const q of cat.authored)if((q.grade??20)===grade)src.set(q.id,q);
 const pool=[];
 for(const [sid,entries] of Object.entries(profile))for(const [id,tier,group] of entries){
  const q=src.get(id);if(!q||q.subject!==sid||q.options?.length!==4||!q.options.includes(q.answer))throw Error('Frågeversionen matchar inte: '+id);
  pool.push({id,subject:sid,tier,group,question:q.question,options:[...q.options],answer:q.answer,explanation:q.explanation,hint:q.hint||null,topic:q.topic||LABELS[sid],fresh:['new-authored-2.53','new-authored-2.55'].includes(q.source)});
 }
 return pool;
}
function snapshot(q,rng){return {...q,options:shuffle(q.options,rng)}}
// Derive group history from existing per-ID records; no storage migration or lost history.
function groupHistory(pool,seen){
 const groups=new Map();
 for(const q of pool){const item=seen[q.id];if(!item||!Number.isFinite(item.at))continue;
  const key=q.subject+'|'+q.group,old=groups.get(key);
  if(!old||item.at>old.at)groups.set(key,item);
 }
 return groups;
}
function ranked(pool,seen,rng,now,groups){
 const own=q=>seen[q.id],group=q=>groups.get(q.subject+'|'+q.group);
 // First truly new concepts, then wrong answers due for review, then unused
 // variants of a previously seen concept, then least recently seen repeats.
 const rank=q=>!group(q)?0:own(q)?.wrong&&now-own(q).at>=86400000?1:!own(q)?2:3;
 return shuffle(pool,rng).sort((a,b)=>rank(a)-rank(b)
  ||(rank(a)===0?Number(b.fresh)-Number(a.fresh):0)
  ||(group(a)?.at??0)-(group(b)?.at??0)
  ||(own(a)?.at??0)-(own(b)?.at??0));
}
function selectRound(pool,mode,seen={},rng=Math.random,now=Date.now()){
 const candidates=pool.filter(q=>mode==='mixed'||q.subject===mode);
 const picked=[],ids=new Set(),groups=new Set(),subjects={},history=groupHistory(pool,seen);
 // Select across tiers with limited repetition of mathematical templates and balanced mixed subjects.
 for(const tier of TIERS){
  let eligible=ranked(candidates.filter(q=>q.tier===tier&&!ids.has(q.id)),seen,rng,now,history);
  const unique=eligible.filter(q=>!groups.has(q.group));if(unique.length)eligible=unique;
  if(mode==='mixed')eligible.sort((a,b)=>(subjects[a.subject]||0)-(subjects[b.subject]||0));
  const q=eligible[0];if(!q)throw Error('För få distinkta frågor i området.');
  picked.push(snapshot(q,rng));ids.add(q.id);groups.add(q.group);subjects[q.subject]=(subjects[q.subject]||0)+1;
 }
 return picked;
}
function start(profile,mode,pool,state,rng=Math.random,now=Date.now(),timed=false){
 const grade=PROFILES[profile]?.grade;if(!grade||state.round&&!state.round.done)throw Error('Fortsätt den pågående omgången först.');
 const questions=selectRound(pool,mode,state.seen,rng,now);
 state.round={profile,mode,grade,questions,index:0,correct:0,lines:[],swaps:[],extra:grade!==20,excluded:[],hint:false,results:[],feedback:null,done:false,score:0,reason:null,timed:grade===20&&!!timed,deadline:grade===20&&timed?now+60000:null};
 return state.round;
}
function mark(state,q,wrong,now){
 state.seen[q.id]={at:now,wrong};
 const keys=Object.keys(state.seen);if(keys.length>5000)for(const k of keys.sort((a,b)=>state.seen[a].at-state.seen[b].at).slice(0,keys.length-5000))delete state.seen[k];
}
function finish(state,reason){
 const r=state.round;if(!r||r.done)return false;
 r.done=true;r.reason=reason;r.deadline=null;
 r.score=reason==='wrong'||reason==='timeout'?failScore(r.correct):scoreFor(r.correct);
 const candidate={score:r.score,lines:r.lines.length,correct:r.correct};
 const previous=state.best[r.mode];
 if(!previous||compare(candidate,previous)<0)state.best[r.mode]=candidate;
 return true;
}
function compare(a,b){return b.score-a.score||a.lines-b.lines}
function board(rows){const sorted=[...rows].sort(compare);return sorted.map((r,i)=>({...r,rank:i&&compare(r,sorted[i-1])===0?0:i+1})).map((r,i,all)=>({...r,rank:r.rank||all.slice(0,i).reverse().find(x=>x.rank)?.rank||1}))}
function credit(state,r){
 const n=r.correct,nReward=MILESTONES[n];if(!nReward)return;
 const key=r.mode+':'+n;if(!state.earned[key]){state.earned[key]=nReward;}
}
function active(state){const r=state.round;if(!r||r.done||r.feedback)throw Error('Ingen aktiv fråga.');return r}
function answer(state,selected,now=Date.now()){
 const r=active(state),q=r.questions[r.index];if(!q.options.includes(selected)||r.excluded.includes(selected))throw Error('Ogiltigt alternativ.');
 if(r.timed&&now>=r.deadline){expire(state,now);return;}
 const right=selected===q.answer;
 mark(state,q,!right,now);
 r.results.push({id:q.id,question:q.question,selected,answer:q.answer,explanation:q.explanation,right});
 if(!right&&r.extra){r.extra=false;r.excluded.push(selected);r.feedback={retry:true,right:false};return;}
 if(right){r.correct++;credit(state,r);r.feedback={retry:false,right:true};if(r.correct===15){finish(state,'win');return;}}
 else{r.feedback={retry:false,right:false};finish(state,'wrong');return;}
 r.deadline=null;
}
function next(state,now=Date.now()){
 const r=state.round;if(!r||r.done||!r.feedback)return false;
 if(!r.feedback.retry){r.index++;r.excluded=[];r.hint=false;}
 r.feedback=null;r.deadline=r.timed?now+60000:null;return true;
}
function expire(state,now=Date.now()){
 const r=state.round;if(!r||r.done||r.feedback||!r.timed||now<r.deadline)return false;
 const q=r.questions[r.index];mark(state,q,true,now);r.results.push({id:q.id,question:q.question,selected:'Tiden gick ut',answer:q.answer,explanation:q.explanation,right:false});r.feedback={right:false,retry:false};return finish(state,'timeout');
}
function clue(q){
 if(q.hint)return q.hint;
 const topic=q.topic||LABELS[q.subject],norm=s=>String(s).toLowerCase().replace(/[^\p{L}\p{N}]+/gu,' ').trim();
 const safe=q.options.some(a=>norm(a)&&norm(topic).includes(norm(a)))?'':topic;
 const tips={matte:'Skriv upp vad som är känt och räkna i rätt ordning.',logik:'Pröva alternativen mot samtliga villkor.',engelska:'Läs hela meningen och kontrollera betydelse och grammatik.',franska:'Tänk på ordklass, genus och sammanhang.',tyska:'Tänk på ordklass, genus och sammanhang.',historia:'Placera händelserna eller personerna i rätt epok.',geografi:'Tänk på läget och sambandet mellan plats och omgivning.',fysik:'Använd rätt fysikalisk princip och kontrollera enheterna.',kemi:'Tänk på partiklarnas egenskaper och hur de reagerar.',biologi:'Tänk på vilken biologisk funktion som efterfrågas.',samhallskunskap:'Skilj mellan begreppets definition och dess konsekvenser.',svenska:'Läs sammanhanget och jämför begreppen.',religion:'Skilj på tradition, praktik och trosuppfattning.'};
 return (safe?'Område: '+safe+'. ':'')+(tips[q.subject]||'Fundera på vilket sammanhang frågan avser.');
}
function lifeline(state,type,pool,rng=Math.random,now=Date.now()){
 const r=active(state);if(!LINES.includes(type)||r.lines.includes(type))return false;
 if(r.timed&&now>=r.deadline){expire(state,now);return false;}
 const q=r.questions[r.index];
 if(type==='halve'){
  const wrong=shuffle(q.options.filter(a=>a!==q.answer&&!r.excluded.includes(a)),rng);
  if(wrong.length<=1)return false;
  r.excluded.push(...wrong.slice(0,wrong.length-1));
 }else if(type==='hint'){r.hint=true;}
 else{
  // Disallow swapping after a wrong answer or after another lifeline altered this question.
  if(r.excluded.length||r.hint)return false;
  const oldIDs=new Set([...r.questions.map(x=>x.id),...r.swaps]),groups=new Set(r.questions.map(x=>x.group));
  const candidates=ranked(pool.filter(x=>x.tier===q.tier&&(r.mode==='mixed'||x.subject===r.mode)&&!oldIDs.has(x.id)),state.seen,rng,now,groupHistory(pool,state.seen));
  const replacement=candidates.find(x=>!groups.has(x.group))||candidates[0];if(!replacement)return false;
  r.swaps.push(q.id);mark(state,q,false,now);r.questions[r.index]=snapshot(replacement,rng);
 }
 r.lines.push(type);return true;
}
function cashOut(state,now=Date.now()){const r=state.round;if(!r||r.done||r.feedback?.retry)return false;if(expire(state,now))return true;return finish(state,'cashout')}
function stars(state){return Object.values(state.earned).reduce((a,b)=>a+b,0)}
function read(storage,profile){const raw=storage.getItem(KEY+profile);if(!raw)return empty();const s=JSON.parse(raw);if(s?.version!==1||!s.earned||!s.best||!s.seen)throw Error('Sparfilen kan inte läsas. Den har bevarats.');return s}
function save(storage,profile,state){storage.setItem(KEY+profile,JSON.stringify(state))}
const api={STEPS,TIERS,MILESTONES,LINES,KEY,LABELS,PROFILES,empty,buildPool,selectRound,start,answer,next,expire,lifeline,clue,cashOut,scoreFor,failScore,compare,board,stars,read,save};
if(typeof module==='object'&&module.exports)module.exports=api;else root.AAMillionaire=api;
})(typeof globalThis==='object'?globalThis:this);
