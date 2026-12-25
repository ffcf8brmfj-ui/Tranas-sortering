/* Tidsbaserad repetition. Endast spelarens egna besvarade källfrågor. */
(function(root){'use strict';
const DAY=86400000,INTERVALS=[1,3,7,14],LIMIT=8,VERSION=1;
const norm=v=>String(v??'').normalize('NFKC').trim().replace(/\s+/gu,' ').toLowerCase();
const legacyText=v=>String(v??'').normalize('NFKC').toLowerCase().replace(/[“”‘’]/g,"'").replace(/[^\p{L}\p{N}]+/gu,' ').trim();
// Content signature detects accidental reuse of a source ID after bank revisions.
function signature(q){let a=2166136261,b=0x9e3779b9;const s=JSON.stringify([norm(q.question),String(q.answer)]);for(let i=0;i<s.length;i++){a=Math.imul(a^s.charCodeAt(i),16777619);b=Math.imul(b^s.charCodeAt(i),1597334677)}return (a>>>0).toString(36)+'.'+(b>>>0).toString(36)}
function buildCatalog(bank,grade,concept=legacyText){
 const entries=new Map(),bySource=new Map(),byExact=new Map(),byLegacy=new Map(),retired=new Map();
 const put=(map,key,r)=>{if(!map.has(key))map.set(key,r);else if(map.get(key)?.key!==r.key)map.set(key,null)};
 for(const [sid,pool] of Object.entries(bank?.__candidatePools||{})){
  for(const record of pool.byGrade.get(grade)||[]){const q=record.q;if(typeof q.id!=='string'||!q.id||typeof q.question!=='string'||!Array.isArray(q.options)||q.options.length!==4||q.options[q.correctIndex]!==q.answer)continue;
   const key=sid+'|'+q.id,r={key,sid,q,topic:record.block.title,concept:concept(q.question),f:signature(q)};if(entries.has(key))continue;entries.set(key,r);
   put(bySource,sid+'|'+q.id,r);put(byExact,sid+'|'+JSON.stringify([norm(q.question),q.answer]),r);put(byLegacy,sid+'|'+JSON.stringify([legacyText(q.question),q.answer]),r);
  }
 }
 // Retired sources are available only for historical lookup; never scheduled as a new question.
 for(const [sid,records] of Object.entries(bank?.__legacyRecords||{}))for(const record of records){
  if(record.block.grade!==grade&&!(sid==='matte'&&[3,5].includes(grade)&&[3,5].includes(record.block.grade)))continue;
  const q=record.q,link=bank.__revisionReplacements?.[q.id];if(!link)continue;
  const replacement=entries.get(sid+'|'+link.id);if(!replacement)continue;
  const key=sid+'|'+q.id,r={key,sid,q,topic:record.block.title,concept:concept(q.question),f:signature(q),retired:true,replacement,equivalent:link.equivalent};
  if(entries.has(key))continue;entries.set(key,r);retired.set(key,r);put(bySource,key,r);
 }
 function resolve(sid,q){const source=q.sourceQuestionId||q.id,match=bySource.get(sid+'|'+source);if(match&&norm(match.q.question)===norm(q.question)&&match.q.answer===q.answer)return match;return byExact.get(sid+'|'+JSON.stringify([norm(q.question),q.answer]))||null}
 function resolveHistory(sid,h){const answer=h.correctAnswer??h.answer,txt=h.textKey;if(typeof txt!=='string'||!txt||typeof answer!=='string')return null;const match=bySource.get(sid+'|'+(h.sourceQuestionId||h.id));if(match&&legacyText(match.q.question)===txt&&match.q.answer===answer)return match;return byLegacy.get(sid+'|'+JSON.stringify([txt,answer]))||null}
 return {entries,resolve,resolveHistory,retired};
}
function validEntry(e,r){return !!r&&!!e&&e.f===r.f&&Number.isInteger(e.s)&&e.s>=-1&&e.s<=3&&Number.isFinite(e.d)&&Number.isFinite(e.m)&&e.m>=0}
function ensure(profile,catalog,now=Date.now()){
 if(profile.repetition?.version===VERSION&&profile.repetition.entries&&typeof profile.repetition.entries==='object'&&!Array.isArray(profile.repetition.entries))return migrateRetired(profile.repetition,catalog,now);
 const state={version:VERSION,entries:{},session:null,answered:0,correct:0,last:null};
 // The old engine did not timestamp history. Seed verified old answers as due now;
 // do NOT invent a date when the player learned something.
 for(const [sid,p] of Object.entries(profile.progress||{}))for(const h of (Array.isArray(p?.history)?p.history:[])){
  if(typeof h.ok!=='boolean')continue;const r=catalog.resolveHistory(sid,h);if(!r)continue;
  state.entries[r.key]={f:r.f,s:-1,d:now,m:h.ok?0:1};
 }
 profile.repetition=state;migrateRetired(state,catalog,now);return true;
}
// Keep original entries and history intact. Transfer schedule only if prompt/facit are identical;
// a substantively different replacement is due as a new task, never awarded prior mastery.
function migrateRetired(state,catalog,now){
 let changed=false;
 for(const [key,r] of catalog.retired||[]){
  const old=state.entries[key],replacement=r.replacement;if(!validEntry(old,r)||state.entries[replacement.key])continue;
  state.entries[replacement.key]=r.equivalent?{...old,f:replacement.f}:{f:replacement.f,s:-1,d:now,m:0};changed=true;
 }
 const s=state.session;
 if(pending(state)){
  const prior=s.queue.slice(0,s.cursor),remaining=s.queue.slice(s.cursor),mapped=[];
  for(const key of remaining){const r=catalog.retired?.get(key),next=r?.replacement.key||key;if(!prior.includes(next)&&!mapped.includes(next))mapped.push(next)}
  if(JSON.stringify(remaining)!==JSON.stringify(mapped)){s.queue=[...prior,...mapped];changed=true}
 }
 return changed;
}
function record(state,r,ok,now=Date.now()){
 if(!state||!r||typeof ok!=='boolean'||!Number.isFinite(now))return false;
 if(r.retired&&r.equivalent)r=r.replacement;
 const old=state.entries[r.key],exists=validEntry(old,r);let s=0,d=now+DAY,m=0;
 if(exists){m=old.m;if(ok){if(old.d>now)return false;s=Math.min(old.s+1,3);d=now+INTERVALS[s]*DAY;m=Math.max(0,m-1)}else{m=Math.min(999,m+1);if(old.d>now)d=Math.min(old.d,d)}}else if(!ok)m=1;
 state.entries[r.key]={f:r.f,s,d,m};return true;
}
function stats(state,catalog,now=Date.now()){
 let due=0,tracked=0,next=null;
 for(const [key,e] of Object.entries(state?.entries||{})){const r=catalog.entries.get(key);if(!validEntry(e,r)||r.retired)continue;tracked++;if(e.d<=now)due++;else if(next===null||e.d<next)next=e.d;}
 return {due,tracked,next};
}
function select(state,catalog,now=Date.now(),limit=LIMIT){
 const ordered=Object.entries(state.entries).filter(([key,e])=>validEntry(e,catalog.entries.get(key))&&!catalog.entries.get(key).retired&&e.d<=now).sort((a,b)=>a[1].d-b[1].d||b[1].m-a[1].m||a[1].s-b[1].s||a[0].localeCompare(b[0]));
 // At most one per knowledge area per pass when there are alternatives.
 const topics=new Map();for(const [key] of ordered){const r=catalog.entries.get(key),topic=r.sid+'|'+r.topic;if(!topics.has(topic))topics.set(topic,[]);topics.get(topic).push(r)}
 const queue=[],concepts=new Set();while(queue.length<limit){let advanced=false;for(const list of topics.values()){while(list.length){const r=list.shift();if(concepts.has(r.concept))continue;concepts.add(r.concept);queue.push(r.key);advanced=true;break}if(queue.length>=limit)break}if(!advanced)break}return queue;
}
function pending(state){const s=state?.session;return !!s&&Array.isArray(s.queue)&&s.queue.length<=LIMIT&&Number.isInteger(s.cursor)&&s.cursor>=0&&s.cursor<s.queue.length}
function start(state,catalog,now=Date.now()){
 if(pending(state))return state.session;const queue=select(state,catalog,now);if(!queue.length)return null;
 state.session={queue,cursor:0,answered:0,correct:0};return state.session;
}
function next(state,catalog,now=Date.now()){
 const s=state?.session;if(!s)return null;
 while(pending(state)){const key=s.queue[s.cursor],r=catalog.entries.get(key),e=state.entries[key];if(validEntry(e,r)&&!r.retired&&e.d<=now)return r;s.cursor++}
 return null;
}
function submit(state,catalog,key,ok,now=Date.now()){
 if(typeof ok!=='boolean'||!pending(state)||state.session.queue[state.session.cursor]!==key)return false;const r=catalog.entries.get(key);if(!validEntry(state.entries[key],r)||r.retired||state.entries[key].d>now)return false;
 record(state,r,ok,now);const s=state.session;s.cursor++;s.answered++;if(ok)s.correct++;state.answered=(state.answered||0)+1;state.correct=(state.correct||0)+(ok?1:0);return true;
}
function finish(state,now=Date.now()){
 const s=state?.session;if(!s||pending(state))return null;if(s.answered>0)state.last={answered:s.answered,correct:s.correct,at:now};state.session=null;return s;
}
const api={DAY,INTERVALS,LIMIT,VERSION,buildCatalog,ensure,record,stats,select,pending,start,next,submit,finish,signature};if(typeof module==='object'&&module.exports)module.exports=api;else root.AARepetition=api;
})(typeof globalThis==='object'?globalThis:this);
