/* Client revision 2.59 – generated; original banks and saved snapshots stay intact. */
(function(root){'use strict';
const edits=/*REPLACEMENTS*/;
const affected=new Set();
for(const e of Object.values(edits))if(e.grade!==20){
 affected.add(e.subject+'|'+e.grade);
 if(e.subject==='matte'&&[3,5].includes(e.grade)){affected.add('matte|3');affected.add('matte|5')}
}
const list=b=>[b.practiceQuestions,b.diagnostic.questions,b.practiceAlternatives||[]];
function applyBank(bank,adult=false){
 if(bank.__qualityRevision==='2.59')return bank;
 const seen=new Set(),pending=[],archive={},aliases={};
 for(const [sid,s] of Object.entries(bank.subjects))for(const b of s.blocks){
  const revision=affected.has(sid+'|'+b.grade),oldBlock={id:b.id,title:b.title,grade:b.grade};
  for(const qs of list(b))for(let i=0;i<qs.length;i++){
   const q=qs[i],e=edits[q.id];
   if(e){
    if(e.subject!==sid||e.grade!==b.grade||JSON.stringify(e.old)!==JSON.stringify([q.question,q.answer,q.options]))throw Error('Frågeversionen stämmer inte: '+q.id);
    seen.add(q.id);aliases[q.id]={id:e.new.id,equivalent:e.equivalent,subject:sid};
   }
   if(revision)(archive[sid]??=[]).push({q,block:oldBlock});
   if(e||revision)pending.push([qs,i,{...q,...(e?e.new:{}),...(revision?{bankRevision:'2.59'}:{})}]);
  }
 }
 const expected=Object.values(edits).filter(e=>(e.grade===20)===adult).length;
 if(seen.size!==expected)throw Error('Frågeversionen är ofullständig');
 for(const [qs,i,q] of pending)qs[i]=q;
 bank.__legacyRecords=archive;bank.__revisionReplacements=aliases;bank.__qualityRevision='2.59';
 return bank;
}
function applyCatalog(cat){
 if(cat.__qualityRevision==='2.59')return cat;
 const seen=new Set(),pending=[];
 for(const [grade,subjects] of Object.entries(cat.profiles))for(const [sid,items] of Object.entries(subjects))for(const row of items){
  const e=edits[row[0]];if(!e)continue;
  if(+grade!==e.grade||sid!==e.subject)throw Error('Fel katalogreferens');
  pending.push([row,e]);seen.add(row[0]);
 }
 if(seen.size!==Object.keys(edits).length)throw Error('Katalogversionen är ofullständig');
 for(const [row,e] of pending){row[0]=e.new.id;row[2]=e.group}
 cat.__qualityRevision='2.59';return cat;
}
const oldByNew=Object.fromEntries(Object.entries(edits).filter(([,e])=>e.equivalent).map(([id,e])=>[e.new.id,id]));
const api={applyBank,applyCatalog,affected,oldByNew};
if(typeof module==='object'&&module.exports)module.exports=api;else root.AAQualityRevision=api;
})(typeof globalThis==='object'?globalThis:this);
