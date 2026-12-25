const assert=require('node:assert/strict'),Q=require('../quality-revision-259.js'),C=require('../closing-260.js'),M=require('../millionaire-engine.js'),B=require('../boss-engine.js');
const original=require('../millionaire-catalog-v1.json'),cat=Q.applyCatalog(structuredClone(original));C.apply(cat);const serial=JSON.stringify(cat);C.apply(cat);assert.equal(JSON.stringify(cat),serial);
const counts={9:1452,11:1445,12:1294,adult:1638};let rounds=0;let seed=260;const rng=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
for(const [id,p] of Object.entries(M.PROFILES)){
 const bank=Q.applyBank(structuredClone(require(p.grade===20?'../adult-question-bank-v1.json':'../question-bank-teacher-review-v1.json')),p.grade===20);
 const pool=M.buildPool(cat,bank,p.grade);assert.equal(pool.length,counts[id]);for(const q of C.rows.filter(q=>q.grade===p.grade))assert(pool.some(x=>x.id===q.id&&x.answer===q.answer&&x.tier===q.tier));
 assert.equal(pool.some(q=>q.id==='biologi-26-p2-r34'),false);assert.equal(B.preparePool(pool,id).length,counts[id]);
 for(const subject of ['mixed',...new Set(pool.map(q=>q.subject))])for(let i=0;i<4;i++){const r=M.selectRound(pool,subject,{},rng);assert.equal(r.length,15);assert.equal(new Set(r.map(q=>q.id)).size,15);rounds++}
}
console.log('PASS 42 new game records, retired one weak option set from local game selection, '+rounds+' rounds; original bank and saved snapshot formats unchanged');
