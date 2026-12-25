'use strict';
const assert=require('node:assert/strict'),path=require('node:path');
const E=require('../millionaire-engine'),B=require('../boss-engine');
const p=path.resolve(process.argv[2]||'/tmp/aa259-preview');
const child=require(path.join(p,'question-bank-teacher-review-v1.json')),adult=require(path.join(p,'adult-question-bank-v1.json')),cat=require(path.join(p,'millionaire-catalog-v1.json')),archive=require(path.join(p,'legacy-question-archive-259.json'));
assert.equal(Object.keys(archive).length,139);
let rounds=0,revised=0,seed=259;
const rng=()=>{seed=(1664525*seed+1013904223)>>>0;return seed/4294967296};
for(const profile of [9,11,12,'adult']){
 const grade=E.PROFILES[profile].grade,pool=E.buildPool(cat,grade===20?adult:child,grade);
 revised+=pool.filter(q=>q.id.endsWith('-r259')).length;
 assert.equal(pool.length,({9:1443,11:1434,12:1283,adult:1628})[profile]);
 B.preparePool(pool,profile);
 for(const mode of ['mixed',...new Set(pool.map(q=>q.subject))]){
  const seen={};for(let n=0;n<8;n++){
   const qs=E.selectRound(pool,mode,seen,rng,Date.now());assert.equal(qs.length,15);assert.equal(new Set(qs.map(q=>q.id)).size,15);
   for(const q of qs)seen[q.id]={at:Date.now(),wrong:false};rounds++;
  }
 }
}
assert.equal(revised,139);
console.log('PASS preview',rounds,'rounds,',revised,'new catalogue IDs, old IDs archived');
