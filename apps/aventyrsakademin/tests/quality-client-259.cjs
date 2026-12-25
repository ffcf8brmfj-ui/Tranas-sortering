'use strict';
const assert=require('node:assert/strict');
const Q=require('../quality-revision-259.js'),W=require('../wallet-sync.js'),R=require('../repetition.js'),M=require('../millionaire-engine.js'),B=require('../boss-engine.js');
const old=require('../question-bank-teacher-review-v1.json'),oldAdult=require('../adult-question-bank-v1.json'),oldCat=require('../millionaire-catalog-v1.json');
const child=Q.applyBank(structuredClone(old)),adult=Q.applyBank(structuredClone(oldAdult),true),cat=Q.applyCatalog(structuredClone(oldCat));
const key=v=>String(v).normalize('NFKC').toLowerCase().replace(/[“”‘’]/g,"'").replace(/[^\p{L}\p{N}]+/gu,' ').trim();
const list=b=>[...b.practiceQuestions,...b.diagnostic.questions,...(b.practiceAlternatives||[])];
assert.equal(Object.keys(child.__revisionReplacements).length,132);assert.equal(Object.keys(adult.__revisionReplacements).length,8);
assert.equal(Object.values(child.subjects).flatMap(s=>s.blocks.flatMap(list)).length,4146);
assert.equal(Object.values(adult.subjects).flatMap(s=>s.blocks.flatMap(list)).length,1388);
for(const [sid,s] of Object.entries(child.subjects))for(const b of s.blocks){
 if(Q.affected.has(sid+'|'+b.grade))assert(list(b).every(q=>q.bankRevision==='2.59'));
 else assert(list(b).every(q=>q.bankRevision!=='2.59'));
}
const damaged=structuredClone(old);damaged.subjects.svenska.blocks.flatMap(list).find(q=>q.id==='svenska-10-p1').answer='changed';const unchanged=JSON.stringify(damaged);assert.throws(()=>Q.applyBank(damaged));assert.equal(JSON.stringify(damaged),unchanged);
const now=Date.parse('2026-12-25T10:00:00Z'),pairedAt='2026-12-22T10:00:00Z';
let proofs=0,newProofs=0,retiredProofs=0,sharedIdProofs=0,mixed=0;
for(const [localKey,grade] of Object.entries({9:3,11:5,12:6}))for(const sid of Object.keys(old.subjects)){
 const ob=old.subjects[sid].blocks.filter(b=>b.grade===grade),nb=child.subjects[sid].blocks.filter(b=>b.grade===grade);
 for(let i=0;i<ob.length;i++){
  if((i+1)%5!==0&&i!==ob.length-1)continue;
  const make=(blocks,isNew)=>{
   const checkpoint=blocks[i].id,seen=new Set();
   const records=blocks.slice(i-i%5,i+1).flatMap(b=>list(b).map(q=>({q,b}))).sort((a,b)=>Number(!!(isNew?b.q.id.endsWith('-r259'):child.__revisionReplacements[b.q.id]))-Number(!!(isNew?a.q.id.endsWith('-r259'):child.__revisionReplacements[a.q.id]))).filter(({q})=>{const k=key(q.question);if(seen.has(k))return false;seen.add(k);return true}).slice(0,5);
   assert.equal(records.length,5);
   return {completed:[checkpoint],history:records.map(({q,b},j)=>({id:q.id,sourceQuestionId:q.id,textKey:key(q.question),correctAnswer:q.answer,selectedAnswer:j===4?q.options.find(o=>o!==q.answer):q.answer,ok:j!==4,sourceTopic:b.title,bankRevision:q.bankRevision||'2.36',blockId:checkpoint,grade,subject:sid,mode:'diagnostic',at:now-1000+j}))};
  };
  const recover=p=>W.recoverDiagnostics({bank:child,progress:{[sid]:p},localKey,pairedAt,now});
  const before=make(ob,false),after=make(nb,true);
  for(const p of [before,after]){
   const snapshot=JSON.stringify(p),actual=recover(p);assert.equal(actual.length,1,sid+' '+grade+' '+p.completed[0]);assert.equal(actual[0].revision,p.history[0].bankRevision);assert.deepEqual(actual[0].answers,p.history.map(h=>({id:h.sourceQuestionId,selected:h.selectedAnswer})));assert.equal(JSON.stringify(p),snapshot);proofs++;
  }
  if(after.history[0].bankRevision==='2.59'){
   newProofs++;if(before.history.some(h=>child.__revisionReplacements[h.id]))retiredProofs++;
   if(after.history.some(h=>!h.id.endsWith('-r259')))sharedIdProofs++;
   // Mixed revision, even if individual questions validate, is never recoverable.
   const bad=structuredClone(after);bad.history[0]=before.history[0];assert.equal(recover(bad).length,0);mixed++;
  }
 }
}
assert.equal(proofs,166);assert(newProofs>0&&retiredProofs>0&&sharedIdProofs>0);
console.log('PASS',proofs,'checkpoint proofs (old + new),',newProofs,'new revision checkpoints,',mixed,'mixed revisions rejected; historical replaced and shared IDs covered');
function candidatePools(bank){
 bank.__candidatePools={};
 for(const [sid,s] of Object.entries(bank.subjects)){const byGrade=new Map();for(const b of s.blocks){if(!byGrade.has(b.grade))byGrade.set(b.grade,[]);byGrade.get(b.grade).push(...list(b).map(q=>({q,block:b})))}bank.__candidatePools[sid]={byGrade}}
 return bank;
}
const rc=R.buildCatalog(candidatePools(child),5);
const changed=rc.retired.get('svenska|svenska-10-p1');assert(changed&&!changed.equivalent);
const equivalent=[...rc.retired.values()].find(r=>r.equivalent);assert(equivalent);
const state={version:1,entries:{[changed.key]:{f:changed.f,s:3,d:now+86400000,m:2},[equivalent.key]:{f:equivalent.f,s:1,d:now-1,m:1}},session:{queue:[changed.key,equivalent.key],cursor:0,answered:0,correct:0},answered:10,correct:8};
const profile={repetition:state},saved=structuredClone(state.entries);assert(R.ensure(profile,rc,now));
assert.deepEqual(state.entries[changed.key],saved[changed.key]);assert.deepEqual(state.entries[equivalent.key],saved[equivalent.key]);
assert.equal(state.entries[changed.replacement.key].s,-1);assert.equal(state.entries[equivalent.replacement.key].s,1);
assert.deepEqual(state.session.queue,[changed.replacement.key,equivalent.replacement.key]);
assert.equal(R.next(state,rc,now).q.answer,'tapper');assert(R.submit(state,rc,changed.replacement.key,true,now));assert.equal(state.answered,11);assert.equal(R.next(state,rc,now).key,equivalent.replacement.key);
assert(!R.ensure(profile,rc,now));assert(!R.select(state,rc,now).includes(changed.key));
console.log('PASS retired repetition entries preserved, pending queue redirected, no inherited mastery for a corrected fact');
let rounds=0;let seed=39;const rng=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
for(const [profile,p] of Object.entries(M.PROFILES)){
 const pool=M.buildPool(cat,p.grade===20?adult:child,p.grade),legacy=M.buildPool(oldCat,p.grade===20?oldAdult:old,p.grade);
 assert.equal(pool.length,legacy.length);
 const oldMap=new Map(legacy.map(q=>[q.id,q]));const replacement=pool.find(q=>q.previousId);assert(replacement&&oldMap.has(replacement.previousId));
 for(const mode of ['mixed',...new Set(pool.map(q=>q.subject))]){const history={};for(let k=0;k<8;k++){const qs=M.selectRound(pool,mode,history,rng,now+k*86400000);assert.equal(qs.length,15);assert.equal(new Set(qs.map(q=>q.id)).size,15);assert.deepEqual(qs.map(q=>q.tier),M.TIERS);for(const q of qs)history[q.id]={at:now+k*86400000,wrong:false};rounds++}}
 const savedGame=M.empty();M.start(profile,'mixed',legacy,savedGame,rng,now);const oldQuestion=structuredClone(savedGame.round.questions[0]);const store={getItem:()=>JSON.stringify(savedGame)};const resumed=M.read(store,profile);assert.deepEqual(resumed.round.questions[0],oldQuestion);M.answer(resumed,oldQuestion.answer,now);
 const b=B.empty(profile);B.start(b,'moss',B.preparePool(legacy,profile),rng);const resumedBoss=B.read(JSON.stringify(b),profile);assert.deepEqual(resumedBoss.active.offers,b.active.offers);const turn=resumedBoss.active.turn;B.choose(resumedBoss,0,turn);B.answer(resumedBoss,resumedBoss.active.offers[0].answer,turn);if(resumedBoss.active.stage!=='won')B.advance(resumedBoss,B.preparePool(pool,profile),turn,rng);
}
console.log('PASS',rounds,'active millionaire rounds and old saved Millionaire/Boss snapshots for four profiles');
