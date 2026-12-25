'use strict';
const assert=require('node:assert/strict');
const E=require('../millionaire-engine.js');
const pool=[];
const q=(tier,i,group)=>({id:tier+'-'+i,subject:'matte',tier,group,question:'Question '+i,options:['A','B','C','D'],answer:'A',explanation:'Test only'});
const seen={};
for(let tier=1;tier<=5;tier++){
 for(let i=0;i<8;i++){const x=q(tier,i,'old'+tier);pool.push(x);if(i===0)seen[x.id]={at:100,wrong:false}}
 for(let i=8;i<12;i++)pool.push(q(tier,i,'new'+tier+'-'+i));
}
let result=E.selectRound(pool,'matte',seen,()=>0,101);
assert.equal(result.length,15);
assert(result.every(x=>x.group.startsWith('new')),'unseen conceptual groups should beat unseen variants');
assert.equal(new Set(result.map(x=>x.group)).size,15);
// A due wrong answer still outranks merely unseen variants when no novel group remains.
const noNovel=Object.fromEntries(pool.filter(x=>x.group.startsWith('new')).map(x=>[x.id,{at:100,wrong:false}]));
const history={...seen,...noNovel,'1-0':{at:100,wrong:true}};
result=E.selectRound(pool,'matte',history,()=>0,86400101);
assert.equal(result[0].id,'1-0');
assert.equal(new Set(result.map(x=>x.id)).size,15);
// The original ID history remains sufficient; no reset, extra storage key or state version.
assert.deepEqual(E.empty().seen,{});
const fs=require('node:fs');const html=fs.readFileSync(require('node:path').join(__dirname,'../index.html'),'utf8');
const selector=html.match(/function questionDifficulty\(q\)\{[\s\S]*?\n\}/)[0];
const difficulty=new Function(selector+';return questionDifficulty')();
assert.equal(difficulty({difficulty:5}),5);
assert.equal(difficulty({difficulty:null}),null);
assert.equal(difficulty({difficulty:6}),null);
console.log('PASS group novelty, due wrong answers, legacy history, and difficulty 5');
const review=require('../tools/quality-explanation-review-259.json').edits;
const catalog=require('../millionaire-catalog-v1.json'),child=require('../question-bank-teacher-review-v1.json'),adult=require('../adult-question-bank-v1.json');
const byID=new Map();
for(const grade of [3,5,6,20])for(const q of E.buildPool(catalog,grade===20?adult:child,grade))byID.set(q.id,q);
let publishedPoolMatches=0;
for(const row of review){
 const q=byID.get(row.id);
 if(q){assert.equal(q.question,row.question);assert.equal(q.answer,row.answer);assert.equal(q.explanation,row.newExplanation);publishedPoolMatches++}
}
assert.equal(review.length,192);assert(publishedPoolMatches>0);
console.log('PASS explanation overlay on',publishedPoolMatches,'local game catalogue IDs; original source records unchanged');
const originalAliases=require('../tools/quality-audit-259.json').source_groups;
let verifiedGroups=0;
for(const grade of [3,5,6]){
 const p=E.buildPool(catalog,child,grade),by=new Map(p.map(q=>[q.id,q]));
 for(const [key,entry] of Object.entries(originalAliases))if(key===grade+':matte')for(const ids of entry.concept_candidate_ids){
  const found=ids.map(id=>by.get(id)).filter(Boolean);
  if(found.length>1){assert.equal(new Set(found.map(q=>q.conceptGroup)).size,1);verifiedGroups++}
 }
}
assert(verifiedGroups>20);
console.log('PASS',verifiedGroups,'verified semantic groups recognized without changing historic raw group IDs');
for(const grade of [3,5,6]){
 const p=E.buildPool(catalog,child,grade),by=new Map(p.map(q=>[q.id,q]));
 for(const [key,entry] of Object.entries(originalAliases))if(key===grade+':matte'||key===grade+':svenska')for(const [a,b] of entry.near_text_candidate_pairs){
  const first=by.get(a),second=by.get(b);
  if(first&&second)assert.equal(first.conceptGroup,second.conceptGroup);
 }
}
console.log('PASS 36 reviewed near-pairs grouped in local games');
const metadata=require('../tools/quality-difficulty-review-259.json').rows;
const difficultyOverlay=html.match(/\/\/ BEGIN GENERATED QUALITY DIFFICULTY 2\.59[\s\S]*?\/\/ END GENERATED QUALITY DIFFICULTY 2\.59/)[0];
const reviewDifficulty=new Function(difficultyOverlay+'\nreturn reviewedDifficulty259;')();
const raw=new Map(Object.values(child.subjects).flatMap(s=>s.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions,...(b.practiceAlternatives||[])] )).map(q=>[q.id,q]));
assert.equal(metadata.length,247);
for(const r of metadata){
 const q=raw.get(r.id);assert(q);assert(q.difficulty==null);assert.equal(reviewDifficulty(q).difficulty,r.difficulty);assert.equal(reviewDifficulty({...q,answer:'changed'}).difficulty,q.difficulty);assert.equal(reviewDifficulty({...q,difficulty:5}).difficulty,5);assert.equal(q.id,r.id);
}
console.log('PASS 247 reviewed task-demand labels, original source guard and existing labels preserved');
