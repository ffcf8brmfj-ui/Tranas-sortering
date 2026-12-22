const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const app=path.resolve(__dirname,'..'),bank=JSON.parse(fs.readFileSync(path.join(app,'question-bank-teacher-review-v1.json'),'utf8'));
const sql=fs.readFileSync(path.join(app,'supabase/migrations/20261222184905_aventyrsakademin_language_review_246.sql'),'utf8');
const key=s=>String(s).normalize('NFKC').toLowerCase().replace(/[^\p{L}\p{N}]+/gu,' ').trim(),quote=s=>"'"+String(s).replaceAll("'","''")+"'";
let count=0;
for(const [sid,g,total,retained] of [['franska',6,236,165],['tyska',5,237,166]]){
 const blocks=bank.subjects[sid].blocks,ids=new Set(),texts=new Set(),all=[];
 assert.equal(blocks.length,12);
 for(const [i,b] of blocks.entries()){
  assert.equal(b.id,sid+'-block-'+(i+1));assert.equal(b.sequence,i+1);assert.equal(b.grade,g);
  const qs=[...b.practiceQuestions,...b.diagnostic.questions],distribution=[0,0,0,0];
  const checkpoint=sid+'-block-'+Math.min(Math.floor(i/5)*5+5,12);
  for(const q of qs){
   assert(!ids.has(q.id));assert(!texts.has(key(q.question)),q.question);
   ids.add(q.id);texts.add(key(q.question));all.push(q);
   assert.equal(q.grade,g);assert.equal(q.bankRevision,'2.46');assert(q.explanation.trim());assert(q.answerWord.trim());
   assert(['translate-to-target','translate-to-sv','context'].includes(q.languageMode));assert.equal(q.options.length,4);assert.equal(new Set(q.options).size,4);assert.equal(q.answer,q.options[q.correctIndex]);distribution[q.correctIndex]++;
   assert(sql.includes("('2.46',"+quote(sid)+","+g+","+quote(q.id)+","+quote(key(q.question))+","+quote(q.answer)+",array["+q.options.map(quote).join(',')+"])"),q.id);
   assert(sql.includes("('2.46',"+quote(sid)+","+g+","+quote(checkpoint)+","+quote(q.id)+")"),q.id);
   if(q.languageMode==='translate-to-target')assert.equal(q.answerWord,q.answer);
   count++;
  }
  assert(Math.max(...distribution)-Math.min(...distribution)<=1,JSON.stringify(distribution));
 }
 assert.equal(all.length,total);assert.equal(all.filter(q=>q.id.endsWith('-r46')).length,70);assert.equal(all.filter(q=>q.id.endsWith('-a46')).length,1);assert.equal(all.filter(q=>!/-[ra]46$/.test(q.id)).length,retained);
 assert(all.some(q=>q.difficulty===3));assert(all.some(q=>q.difficulty===2));
}
assert.equal(count,473);assert.equal(Object.values(bank.subjects).flatMap(s=>s.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions])).length,4146);
console.log('PASS '+count+' language records and revision-specific server rules');
