'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const E=require('../millionaire-engine.js'),cat=require('../millionaire-catalog-v1.json'),child=require('../question-bank-teacher-review-v1.json'),adult=require('../adult-question-bank-v1.json');
let seed=17;const rng=()=>{seed=(1664525*seed+1013904223)>>>0;return seed/4294967296};
let rounds=0,dupes=0;
const pools={};
for(const [id,p] of Object.entries(E.PROFILES)){
 const pool=pools[id]=E.buildPool(cat,p.grade===20?adult:child,p.grade);
 for(const mode of ['mixed',...new Set(pool.map(q=>q.subject))]){
  const history={};
  for(let i=0;i<20;i++){
   let qs=E.selectRound(pool,mode,history,rng,100000000+i*86400000);
   assert.equal(qs.length,15);assert.equal(new Set(qs.map(q=>q.id)).size,15);assert.deepEqual(qs.map(q=>q.tier),E.TIERS);
   assert(qs.every(q=>mode==='mixed'||q.subject===mode));assert(qs.every(q=>q.options.length===4&&q.options.includes(q.answer)));
   if(new Set(qs.map(q=>q.group)).size!==15)dupes++;
   for(const q of qs)history[q.id]={at:i*86400000,wrong:false};rounds++;
  }
 }
}
const s=E.empty(),pool=pools.adult;
const win=()=>{while(!s.round.done){const q=s.round.questions[s.round.index];E.answer(s,q.answer,0);if(!s.round.done)E.next(s,0)}};
E.start('adult','matte',pool,s,rng,0);
assert(E.lifeline(s,'swap',pool,rng,0));assert(!E.lifeline(s,'swap',pool,rng,0));
assert(E.lifeline(s,'halve',pool,rng,0));assert.equal(s.round.excluded.length,2);
assert(E.lifeline(s,'hint',pool,rng,0));assert(E.clue(s.round.questions[0]));
win();assert.equal(s.round.score,1000000);assert.equal(E.stars(s),6);assert.equal(s.best.matte.lines,3);
E.start('adult','matte',pool,s,rng,86400000);win();assert.equal(E.stars(s),6);assert.equal(s.best.matte.lines,0);
E.start('adult','mixed',pool,s,rng,86400000);win();assert.equal(E.stars(s),12);
E.start('adult','kemi',pool,s,rng,0);for(let i=0;i<6;i++){E.answer(s,s.round.questions[i].answer,0);E.next(s,0)}
E.answer(s,s.round.questions[6].options.find(a=>a!==s.round.questions[6].answer),0);assert.equal(s.round.score,E.STEPS[4]);assert.equal(E.stars(s),13);
const c=E.empty();E.start('9','mixed',pools[9],c,rng,0,true);assert(!c.round.timed);
let q=c.round.questions[0];E.answer(c,q.options.find(a=>a!==q.answer),1);assert(c.round.feedback.retry&&!c.round.done&&!c.round.extra);assert(!E.cashOut(c));E.next(c,2);E.answer(c,q.answer,3);E.next(c,4);assert.equal(c.round.correct,1);
q=c.round.questions[1];E.answer(c,q.options.find(a=>a!==q.answer),5);assert(c.round.done);assert.equal(c.round.score,0);
const t=E.empty();E.start('adult','mixed',pool,t,rng,1000,true);assert(!E.expire(t,60999));assert(E.expire(t,61000));assert.equal(t.round.reason,'timeout');
const storage=new Map([['aventyrsakademin-block-v1','sentinel'],['aventyrsakademin-adult-v1','sentinel'],['aventyrsakademin-wallet-auth-v1','sentinel']]);const st={getItem:k=>{assert(k.startsWith(E.KEY));return storage.get(k)||null},setItem:(k,v)=>{assert(k.startsWith(E.KEY));storage.set(k,v)}};
E.save(st,'adult',s);assert.deepEqual(E.read(st,'adult'),s);assert.deepEqual(E.read(st,'9'),E.empty());assert.equal(storage.get('aventyrsakademin-block-v1'),'sentinel');
assert.deepEqual(E.board([{score:50,lines:2},{score:50,lines:1},{score:50,lines:1},{score:25,lines:0}]).map(x=>x.rank),[1,1,3,4]);
assert.equal(cat.authored.length,270);assert.equal(new Set(cat.authored.map(q=>q.id)).size,270);
const recent=cat.authored.filter(q=>q.id.startsWith("mil-253-"));assert.equal(recent.length,120);for(const sid of new Set(recent.map(q=>q.subject)))for(const tier of [3,4,5])assert.equal(recent.filter(q=>q.subject===sid&&q.tier===tier).length,4);
const added=cat.authored.filter(q=>q.source==='new-authored-2.55');
assert.equal(added.length,70);
for(const [id,p] of Object.entries(E.PROFILES)){
 const authored=added.filter(q=>q.grade===p.grade);
 assert.equal(authored.length,p.grade===20?40:10);
 const ids=new Set(pools[id].map(q=>q.id));
 for(const q of added)assert.equal(ids.has(q.id),q.grade===p.grade);
}
for(const sid of Object.keys(cat.profiles['20']))for(const tier of [4,5])assert.equal(added.filter(q=>q.grade===20&&q.subject===sid&&q.tier===tier).length,2);
const first=E.selectRound(pools.adult,"matte",{},rng);assert(first.slice(5,9).every(q=>q.id.startsWith("mil-253-")));
const sw=fs.readFileSync(path.join(__dirname,'../sw.js'),'utf8');for(const file of ['millionaire.html','millionaire.css?rev=2.52','millionaire.js?rev=2.60','millionaire-engine.js?rev=2.60','millionaire-catalog-v1.json?rev=2.55'])assert(sw.includes("'./"+file+"'"));
console.log({rounds,nearTemplateFallbackRounds:dupes,poolCounts:Object.fromEntries(Object.entries(pools).map(([k,v])=>[k,v.length])),newAuthored:cat.authored.length});
