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
