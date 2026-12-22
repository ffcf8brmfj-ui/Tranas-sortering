'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const O=require('../learning-overview'),C=require('../learning-catalog'),bank=require('../question-bank-teacher-review-v1.json');
const now=Date.now(),make=(grade)=>({stars:12,correct:12,subjects:{matte:{total:20,correct:12}},progress:{matte:{blockIndex:5,completed:[],history:Array.from({length:20},(_,i)=>({ok:i>=10||i<5,at:now-20000+i*500,selectedAnswer:'PRIVATE_FREE_TEXT'})),lastDiagnostic:{blockId:bank.subjects.matte.blocks.filter(b=>b.grade===grade)[4].id,correct:4,total:5,passed:true}}}});
const topic=(grade)=>C[grade][0][3][0],model=(sid,g)=>sid==='matte'?[{topic:topic(g),state:'review',count:6,right:2},{topic:C[g][0][3][1],state:'stable',count:4,right:4}]:[];
const build=(key,g)=>O.summary(make(g),g,bank,model,()=>({due:7,tracked:10}),now);
for(const g of [3,5,6]){
 const profile=make(g),old=JSON.stringify(profile),s=O.summary(profile,g,bank,model,()=>({due:7,tracked:10}),now);
 assert(O.valid(s,g));assert.equal(JSON.stringify(profile),old);assert.equal(s[4][0][0],5);assert.equal(s[4][0][1],1);assert.deepEqual(s[4][0].slice(4,10),[4,5,10,10,10,5]);assert(!JSON.stringify(s).includes('PRIVATE_FREE_TEXT'));assert(O.render(s,g).includes('50 procentenheter'));assert(O.render(s,g).includes('Börja med dagens repetition'));assert(O.render(s,g).includes('Stabila svar'));assert(O.render(s,g).includes('Spargrisen är separat'));
 assert(C[g].every(([sid,,n,topics])=>bank.subjects[sid].blocks.filter(b=>b.grade===g).length===n&&topics.length>=1));
 const mutated=structuredClone(s);mutated[4][0][10][0][0]='private';assert(!O.valid(mutated,g));assert(!O.render(mutated,g).includes('private'));
 const changed=structuredClone(s);changed[4][0][0]=999;assert(!O.valid(changed,g));
 const blank=O.summary({stars:0,correct:0,subjects:{},progress:{}},g,bank,()=>[],()=>({due:0,tracked:0}));assert(O.valid(blank,g));assert(O.render(blank,g).includes('Inga ordinarie svar ännu'));
}
assert(!O.valid(build('11',5),6));assert(!O.valid(build('11',5),20));assert.equal(O.summary(make(6),20,bank,model,()=>null),null);
(async()=>{
 let uid='child-a',calls=[],status=[],enabled=false,shouldFail=false,read=0;
 const client={rpc:async(name,args)=>{calls.push({name,args});if(shouldFail)throw Error('offline');return {data:name==='aa_learning_child_enabled'?enabled:'stored'}}};
 const makeUpload=()=>O.createUpload({getSummary:(key,g)=>{read++;assert.equal(key,'11');return build(key,g)},authUid:()=>uid,onStatus:x=>status.push(x)});
 let up=makeUpload();const b={uid:'child-a',profile:{id:'profile-a',local_key:'11',grade:5}};
 await up(client,b);assert.equal(read,0);assert.deepEqual(calls.map(x=>x.name),['aa_learning_child_enabled']);assert.equal(status.at(-1),'disabled');
 enabled=true;up=makeUpload();await up(client,b);assert.equal(read,1);assert.equal(calls.at(-1).name,'aa_learning_upload');assert.equal(calls.at(-1).args.p_profile,'profile-a');assert(O.valid(calls.at(-1).args.p_summary,5));assert.equal(status.at(-1),'stored');const n=calls.length;await up(client,b);assert.equal(calls.length,n);
 uid='parent';await makeUpload()(client,b);assert.equal(calls.length,n);
 uid='child-a';shouldFail=true;await makeUpload()(client,b);assert.equal(status.at(-1),'unavailable');
 const change={rpc:async()=>{uid='child-b';return {data:true}}};await makeUpload()(change,b);assert.equal(read,1);
 const migration=fs.readFileSync(path.join(__dirname,'../supabase/migrations/20261222144803_aventyrsakademin_learning_overview.sql'),'utf8');
 const wire=JSON.parse(migration.match(/limits jsonb:='([^']+)'/)[1]);assert.deepEqual(wire,Object.fromEntries(Object.entries(C).map(([g,rows])=>[g,rows.map(r=>[r[2],r[3].length])])));
 console.log('Learning overview: all grades, progress, diagnostics, topics, recent trend, privacy, zero data, isolation, opt-in and retry passed');
})().catch(e=>{console.error(e);process.exitCode=1});
