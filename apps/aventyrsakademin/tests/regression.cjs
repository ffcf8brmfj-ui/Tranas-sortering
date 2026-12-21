// Run with node apps/aventyrsakademin/tests/regression.cjs
// Tests use a simulated DOM and timers, not production users or browser storage.
const vm=require('node:vm'),fs=require('node:fs'),assert=require('node:assert/strict');
const path=require('node:path');
const appDir=path.resolve(__dirname,'..');
const bank=JSON.parse(fs.readFileSync(path.join(appDir,'question-bank-teacher-review-v1.json'),'utf8'));

// New Swedish levels: source records are unique even across the prior bank.
// Preserve punctuation/case in answer options because spelling exercises test them.
const newSwedishIds=['svenska-block-27','svenska-block-28','svenska-block-29','svenska-block-30'];
const newSwedish=bank.subjects.svenska.blocks.filter(b=>newSwedishIds.includes(b.id));
assert.deepEqual(newSwedish.map(b=>b.grade),[3,3,5,6]);
assert(newSwedish.every(b=>b.practiceQuestions.length===11 && b.diagnostic.questions.length===0));
const questionKey=s=>String(s).normalize('NFKC').toLowerCase().replace(/[^\p{L}\p{N}]+/gu,' ').trim();
const oldKeys=new Set(Object.entries(bank.subjects).flatMap(([sid,s])=>s.blocks.filter(b=>sid!=='svenska'||!newSwedishIds.includes(b.id)).flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions].map(q=>questionKey(q.question)))));
const newKeys=new Set();
for(const b of newSwedish)for(const q of b.practiceQuestions){
 const key=questionKey(q.question);assert(!oldKeys.has(key)&&!newKeys.has(key),q.question);newKeys.add(key);
 assert.equal(q.grade,b.grade);assert.equal(q.options.length,4);assert.equal(new Set(q.options).size,4);assert.equal(q.answer,q.options[q.correctIndex]);assert(q.explanation.trim());assert.equal(q.lgr22ReviewStatus,'provisional_teacher_review_required');
}
assert.equal(newKeys.size,44);
assert.deepEqual([0,1,2,3].map(i=>newSwedish.flatMap(b=>b.practiceQuestions).filter(q=>q.correctIndex===i).length),[11,11,11,11]);


// The 2.28 Swedish refresh replaces repeated template stems without changing levels.
const conceptKey=v=>questionKey(String(v).replace(/^du ska förklara detta för en klasskamrat:\s*/i,'').replace(/^vilket begrepp passar beskrivningen:\s*/i,'').replace(/^vilket ämnesord beskriver följande\?\s*/i,'').replace(/^välj rätt begrepp[.:]?\s*/i,'').replace(/^vilket ord hör ihop med beskrivningen\?\s*/i,'').replace(/^vilket begrepp beskrivs\?\s*/i,'').replace(/\s+vilket begrepp menas\??\s*$/i,'').replace(/\s*\.{2,}\s*/g,' ').replace(/[.…]+$/g,''));
for(const [grade,levelCount,replacementCount,questionCount] of [[3,12,49,123],[5,10,44,102],[6,8,41,78]]){
 const blocks=bank.subjects.svenska.blocks.filter(b=>b.grade===grade);
 assert(blocks.length>=levelCount);
 const qs=blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
 assert(qs.length>=questionCount);
 assert.equal(new Set(qs.map(q=>conceptKey(q.question))).size,qs.length);
 assert.equal(qs.filter(q=>q.source==='new-authored-draft-2.28').length,replacementCount);
 for(const q of qs){assert.equal(q.grade,grade);assert.equal(q.options.length,4);assert.equal(new Set(q.options).size,4);assert.equal(q.options[q.correctIndex],q.answer);assert(q.explanation.trim());}
 for(const q of qs.filter(q=>q.source==='new-authored-draft-2.28'))assert(q.id.endsWith('-r28'));
}


// English 2.29: replace repetitive stems, keep original levels, append one per grade.
const englishExpansionIds=['engelska-block-29','engelska-block-30','engelska-block-31'];
const englishExpansion=bank.subjects.engelska.blocks.filter(b=>englishExpansionIds.includes(b.id));
assert.deepEqual(englishExpansion.map(b=>b.grade),[3,5,6]);
assert(englishExpansion.every(b=>b.practiceQuestions.length===11 && b.diagnostic.questions.length===0));
for(const [grade,levelCount,replacementCount,questionCount] of [[3,13,61,135],[5,9,50,87],[6,9,50,88]]){
 const blocks=bank.subjects.engelska.blocks.filter(b=>b.grade===grade);
 assert(blocks.length>=levelCount);
 const qs=blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
 assert(qs.length>=questionCount);
 assert.equal(new Set(qs.map(q=>conceptKey(q.question))).size,qs.length);
 assert.equal(qs.filter(q=>q.source==='new-authored-draft-2.29').length,replacementCount);
 for(const q of qs){assert.equal(q.grade,grade);assert.equal(q.options.length,4);assert.equal(new Set(q.options).size,4);assert.equal(q.options[q.correctIndex],q.answer);assert(q.explanation.trim());}
 for(const q of qs.filter(q=>q.source==='new-authored-draft-2.29'))assert(q.id.endsWith('-r29'));
}
const englishNew=bank.subjects.engelska.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]).filter(q=>['new-authored-draft-2.29','new-authored-draft-2.29-expansion'].includes(q.source));
assert.equal(englishNew.length,194);
assert.equal(new Set(englishNew.map(q=>questionKey(q.question))).size,194);
const restKeys=new Set(Object.entries(bank.subjects).flatMap(([sid,s])=>s.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions].filter(q=>sid!=='engelska'||!['new-authored-draft-2.29','new-authored-draft-2.29-expansion'].includes(q.source)).map(q=>questionKey(q.question)))));
for(const q of englishNew)assert(!restKeys.has(questionKey(q.question)),q.question);

// Geography 2.30: preserve original level order, refresh repeated prompts and append one level per grade.
const geographyOriginalIds=[["geografi-block-1","geografi-block-2","geografi-block-3","geografi-block-4","geografi-block-12","geografi-block-20","geografi-block-21","geografi-block-22","geografi-block-23"],["geografi-block-8","geografi-block-9","geografi-block-13","geografi-block-14","geografi-block-15","geografi-block-16","geografi-block-17"],["geografi-block-5","geografi-block-6","geografi-block-7","geografi-block-10","geografi-block-11","geografi-block-18","geografi-block-19"]];
const geographyExpIds=['geografi-block-24','geografi-block-25','geografi-block-26'];
const geographyBlocks=bank.subjects.geografi.blocks;
const geographyQs=geographyBlocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
for(const [i,[grade,levels,replaced,added,questions]] of [[3,10,68,23,126],[5,8,58,13,102],[6,8,61,15,101]].entries()){
 const blocks=geographyBlocks.filter(b=>b.grade===grade);
 assert.deepEqual(blocks.slice(0,geographyOriginalIds[i].length).map(b=>b.id),geographyOriginalIds[i]);
 assert.equal(blocks[geographyOriginalIds[i].length].id,geographyExpIds[i]);
 assert(blocks.length>=levels);
 const qs=blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
 assert(qs.length>=questions);
 assert.equal(new Set(qs.map(q=>conceptKey(q.question))).size,qs.length);
 assert.equal(qs.filter(q=>q.source==='new-authored-draft-2.30').length,replaced);
 assert.equal(qs.filter(q=>['new-authored-draft-2.30-addition','new-authored-draft-2.30-expansion'].includes(q.source)).length,added);
 for(const b of blocks){assert(b.practiceQuestions.length+b.diagnostic.questions.length>=11);for(const q of [...b.practiceQuestions,...b.diagnostic.questions]){
 assert.equal(q.grade,grade);assert.equal(q.options.length,4);assert.equal(new Set(q.options).size,4);assert.equal(q.options[q.correctIndex],q.answer);assert(q.explanation.trim());}}
 for(const q of qs.filter(q=>q.source==='new-authored-draft-2.30'))assert(q.id.endsWith('-r30'));
}
const geographyNew=geographyQs.filter(q=>q.source?.startsWith('new-authored-draft-2.30'));
assert.equal(geographyNew.length,238);
assert.equal(new Set(geographyNew.map(q=>questionKey(q.question))).size,238);
assert.deepEqual([0,1,2,3].map(i=>geographyNew.filter(q=>q.correctIndex===i).length),[59,59,60,60]);
const otherGeographyKeys=new Set(Object.entries(bank.subjects).flatMap(([sid,s])=>s.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions].filter(q=>sid!=='geografi'||!q.source?.startsWith('new-authored-draft-2.30')).map(q=>questionKey(q.question)))));
for(const q of geographyNew)assert(!otherGeographyKeys.has(questionKey(q.question)),q.question);
assert(!geographyQs.some(q=>/hitta en gata i en stad/i.test(q.question)&&q.answer==='Berggrundskarta'));

// History 2.31: preserve original level order, refresh repeated prompts and append one level per grade.
const historyOriginalIds=[["historia-block-7","historia-block-8","historia-block-12","historia-block-13","historia-block-20","historia-block-21","historia-block-22","historia-block-23","historia-block-24"],["historia-block-1","historia-block-2","historia-block-3","historia-block-4","historia-block-5","historia-block-6","historia-block-14","historia-block-15"],["historia-block-9","historia-block-10","historia-block-11","historia-block-16","historia-block-17","historia-block-18","historia-block-19"]];
const historyExpIds=['historia-block-25','historia-block-26','historia-block-27'];
const historyBlocks=bank.subjects.historia.blocks;
const historyQs=historyBlocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
for(const [i,[grade,levels,replaced,added,questions]] of [[3,10,69,18,131],[5,9,55,18,112],[6,8,46,12,105]].entries()){
 const blocks=historyBlocks.filter(b=>b.grade===grade);
 assert.deepEqual(blocks.slice(0,historyOriginalIds[i].length).map(b=>b.id),historyOriginalIds[i]);
 assert.equal(blocks[historyOriginalIds[i].length].id,historyExpIds[i]);
 assert(blocks.length>=levels);
 const qs=blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
 assert(qs.length>=questions);
 assert.equal(new Set(qs.map(q=>conceptKey(q.question))).size,qs.length);
 assert.equal(qs.filter(q=>q.source==='new-authored-draft-2.31').length,replaced);
 assert.equal(qs.filter(q=>['new-authored-draft-2.31-addition','new-authored-draft-2.31-expansion'].includes(q.source)).length,added);
 for(const b of blocks){assert(b.practiceQuestions.length+b.diagnostic.questions.length>=11);for(const q of [...b.practiceQuestions,...b.diagnostic.questions]){
 assert.equal(q.grade,grade);assert.equal(q.options.length,4);assert.equal(new Set(q.options).size,4);assert.equal(q.options[q.correctIndex],q.answer);assert(q.explanation.trim());}}
 for(const q of qs.filter(q=>q.source==='new-authored-draft-2.31'))assert(q.id.endsWith('-r31'));
}
const historyNew=historyQs.filter(q=>q.source?.startsWith('new-authored-draft-2.31'));
assert.equal(historyNew.length,218);
assert.equal(new Set(historyNew.map(q=>questionKey(q.question))).size,218);
assert.deepEqual([0,1,2,3].map(i=>historyNew.filter(q=>q.correctIndex===i).length),[54,55,55,54]);
const otherHistoryKeys=new Set(Object.entries(bank.subjects).flatMap(([sid,s])=>s.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions].filter(q=>sid!=='historia'||!q.source?.startsWith('new-authored-draft-2.31')).map(q=>questionKey(q.question)))));
for(const q of historyNew)assert(!otherHistoryKeys.has(questionKey(q.question)),q.question);

// Religion 2.32: preserve original level order, replace recurring templates and add one level per grade.
const religionOriginalIds=[["religion-block-1","religion-block-2","religion-block-3","religion-block-4","religion-block-5","religion-block-14","religion-block-15","religion-block-25","religion-block-26","religion-block-27"],["religion-block-6","religion-block-7","religion-block-8","religion-block-13","religion-block-16","religion-block-17","religion-block-18","religion-block-19","religion-block-20"],["religion-block-9","religion-block-10","religion-block-11","religion-block-12","religion-block-21","religion-block-22","religion-block-23","religion-block-24"]];
const religionExpIds=['religion-block-28','religion-block-29','religion-block-30'];
const religionBlocks=bank.subjects.religion.blocks;
const religionQs=religionBlocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
for(const [i,[grade,levels,replaced,added,questions]] of [[3,11,69,26,125],[5,10,52,41,110],[6,9,58,27,99]].entries()){
 const blocks=religionBlocks.filter(b=>b.grade===grade);
 assert.deepEqual(blocks.slice(0,religionOriginalIds[i].length).map(b=>b.id),religionOriginalIds[i]);
 assert.equal(blocks[religionOriginalIds[i].length].id,religionExpIds[i]);
 assert(blocks.length>=levels);
 const qs=blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
 assert(qs.length>=questions);
 assert.equal(new Set(qs.map(q=>conceptKey(q.question))).size,qs.length);
 assert.equal(qs.filter(q=>q.source==='new-authored-draft-2.32').length,replaced);
 assert.equal(qs.filter(q=>['new-authored-draft-2.32-addition','new-authored-draft-2.32-expansion'].includes(q.source)).length,added);
 for(const b of blocks){assert(b.practiceQuestions.length+b.diagnostic.questions.length>=11);for(const q of [...b.practiceQuestions,...b.diagnostic.questions]){
 assert.equal(q.grade,grade);assert.equal(q.options.length,4);assert.equal(new Set(q.options).size,4);assert.equal(q.options[q.correctIndex],q.answer);assert(q.explanation.trim());}}
 for(const q of qs.filter(q=>q.source==='new-authored-draft-2.32'))assert(q.id.endsWith('-r32'));
}
const religionNew=religionQs.filter(q=>q.source?.startsWith('new-authored-draft-2.32'));
assert.equal(religionNew.length,273);
assert.equal(new Set(religionNew.map(q=>questionKey(q.question))).size,273);
assert.deepEqual([0,1,2,3].map(i=>religionNew.filter(q=>q.correctIndex===i).length),[69,68,68,68]);
const otherReligionKeys=new Set(Object.entries(bank.subjects).flatMap(([sid,s])=>s.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions].filter(q=>sid!=='religion'||!q.source?.startsWith('new-authored-draft-2.32')).map(q=>questionKey(q.question)))));
for(const q of religionNew)assert(!otherReligionKeys.has(questionKey(q.question)),q.question);

// Civics 2.33: rebuild recurring templates, preserve level identifiers/order and append a level per grade.
const civicsOriginalIds=[["samhällskunskap-block-1","samhällskunskap-block-2","samhallskunskap-block-3","samhallskunskap-block-4","samhallskunskap-block-5","samhallskunskap-block-6","samhallskunskap-block-7","samhallskunskap-block-8","samhallskunskap-block-9"],["samhallskunskap-block-10","samhallskunskap-block-11","samhallskunskap-block-12","samhallskunskap-block-13","samhallskunskap-block-14","samhallskunskap-block-15","samhallskunskap-block-16"],["samhallskunskap-block-17","samhallskunskap-block-18","samhallskunskap-block-19","samhallskunskap-block-20","samhallskunskap-block-21","samhallskunskap-block-22","samhallskunskap-block-23"]];
const civicsOldQuestionIds=new Set(["samhällskunskap-1-p1","samhällskunskap-1-p2","samhällskunskap-1-p3","samhällskunskap-1-p4","samhällskunskap-1-p5","samhällskunskap-1-p6","samhällskunskap-1-p7","samhällskunskap-1-p8","samhällskunskap-2-p1","samhällskunskap-2-p2","samhällskunskap-2-p3","samhällskunskap-2-p4","samhällskunskap-2-p5","samhällskunskap-2-p6","samhällskunskap-2-p7","samhällskunskap-2-p8","samhallskunskap-3-p1","samhallskunskap-3-p2","samhallskunskap-3-p3","samhallskunskap-3-p4","samhallskunskap-3-p5","samhallskunskap-3-p6","samhallskunskap-3-p7","samhallskunskap-3-p8","samhallskunskap-3-p9","samhallskunskap-3-p10","samhallskunskap-4-p1","samhallskunskap-4-p2","samhallskunskap-4-p3","samhallskunskap-4-p4","samhallskunskap-4-p5","samhallskunskap-4-p6","samhallskunskap-4-p7","samhallskunskap-4-p8","samhallskunskap-4-p9","samhallskunskap-4-p10","samhallskunskap-5-p1","samhallskunskap-5-p2","samhallskunskap-5-p3","samhallskunskap-5-p4","samhallskunskap-5-p5","samhallskunskap-5-p6","samhallskunskap-5-p7","samhallskunskap-5-p8","samhallskunskap-5-p9","samhallskunskap-5-p10","samhallskunskap-6-p1","samhallskunskap-6-p2","samhallskunskap-6-p3","samhallskunskap-6-p4","samhallskunskap-6-p5","samhallskunskap-6-p6","samhallskunskap-6-p7","samhallskunskap-6-p8","samhallskunskap-6-p9","samhallskunskap-6-p10","samhallskunskap-7-p1","samhallskunskap-7-p2","samhallskunskap-7-p3","samhallskunskap-7-p4","samhallskunskap-7-p5","samhallskunskap-7-p6","samhallskunskap-7-p7","samhallskunskap-7-p8","samhallskunskap-7-p9","samhallskunskap-7-p10","samhallskunskap-8-p1","samhallskunskap-8-p2","samhallskunskap-8-p3","samhallskunskap-8-p4","samhallskunskap-8-p5","samhallskunskap-8-p6","samhallskunskap-8-p7","samhallskunskap-8-p8","samhallskunskap-8-p9","samhallskunskap-9-p1","samhallskunskap-9-p2","samhallskunskap-9-p3","samhallskunskap-9-p4","samhallskunskap-9-p5","samhallskunskap-9-p6","samhallskunskap-9-p7","samhallskunskap-9-p8","samhallskunskap-9-p9","samhallskunskap-9-p10","samhallskunskap-10-p1","samhallskunskap-10-p2","samhallskunskap-10-p3","samhallskunskap-10-p4","samhallskunskap-10-p5","samhallskunskap-10-p6","samhallskunskap-10-p7","samhallskunskap-10-p8","samhallskunskap-10-p9","samhallskunskap-10-p10","samhallskunskap-11-p1","samhallskunskap-11-p2","samhallskunskap-11-p3","samhallskunskap-11-p4","samhallskunskap-11-p5","samhallskunskap-11-p6","samhallskunskap-11-p7","samhallskunskap-11-p8","samhallskunskap-11-p9","samhallskunskap-11-p10","samhallskunskap-12-p1","samhallskunskap-12-p2","samhallskunskap-12-p3","samhallskunskap-12-p4","samhallskunskap-12-p5","samhallskunskap-12-p6","samhallskunskap-12-p7","samhallskunskap-12-p8","samhallskunskap-12-p9","samhallskunskap-13-p1","samhallskunskap-13-p2","samhallskunskap-13-p3","samhallskunskap-13-p4","samhallskunskap-13-p5","samhallskunskap-13-p6","samhallskunskap-13-p7","samhallskunskap-13-p8","samhallskunskap-13-p9","samhallskunskap-13-p10","samhallskunskap-14-p1","samhallskunskap-14-p2","samhallskunskap-14-p3","samhallskunskap-14-p4","samhallskunskap-14-p5","samhallskunskap-14-p6","samhallskunskap-14-p7","samhallskunskap-14-p8","samhallskunskap-14-p9","samhallskunskap-14-p10","samhallskunskap-15-p1","samhallskunskap-15-p2","samhallskunskap-15-p3","samhallskunskap-15-p4","samhallskunskap-15-p5","samhallskunskap-15-p6","samhallskunskap-15-p7","samhallskunskap-15-p8","samhallskunskap-15-p9","samhallskunskap-15-p10","samhallskunskap-16-p1","samhallskunskap-16-p2","samhallskunskap-16-p3","samhallskunskap-16-p4","samhallskunskap-16-p5","samhallskunskap-16-p6","samhallskunskap-16-p7","samhallskunskap-16-p8","samhallskunskap-16-p9","samhallskunskap-16-p10","samhallskunskap-17-p1","samhallskunskap-17-p2","samhallskunskap-17-p3","samhallskunskap-17-p4","samhallskunskap-17-p5","samhallskunskap-17-p6","samhallskunskap-17-p7","samhallskunskap-17-p8","samhallskunskap-17-p9","samhallskunskap-17-p10","samhallskunskap-18-p1","samhallskunskap-18-p2","samhallskunskap-18-p3","samhallskunskap-18-p4","samhallskunskap-18-p5","samhallskunskap-18-p6","samhallskunskap-18-p7","samhallskunskap-18-p8","samhallskunskap-18-p9","samhallskunskap-18-p10","samhallskunskap-19-p1","samhallskunskap-19-p2","samhallskunskap-19-p3","samhallskunskap-19-p4","samhallskunskap-19-p5","samhallskunskap-19-p6","samhallskunskap-19-p7","samhallskunskap-19-p8","samhallskunskap-19-p9","samhallskunskap-19-p10","samhallskunskap-20-p1","samhallskunskap-20-p2","samhallskunskap-20-p3","samhallskunskap-20-p4","samhallskunskap-20-p5","samhallskunskap-20-p6","samhallskunskap-20-p7","samhallskunskap-20-p8","samhallskunskap-20-p9","samhallskunskap-20-p10","samhallskunskap-21-p1","samhallskunskap-21-p2","samhallskunskap-21-p3","samhallskunskap-21-p4","samhallskunskap-21-p5","samhallskunskap-21-p6","samhallskunskap-21-p7","samhallskunskap-21-p8","samhallskunskap-21-p9","samhallskunskap-21-p10","samhallskunskap-22-p1","samhallskunskap-22-p2","samhallskunskap-22-p3","samhallskunskap-22-p4","samhallskunskap-22-p5","samhallskunskap-22-p6","samhallskunskap-22-p7","samhallskunskap-22-p8","samhallskunskap-22-p9","samhallskunskap-22-p10","samhallskunskap-23-p1","samhallskunskap-23-p2","samhallskunskap-23-p3","samhallskunskap-23-p4","samhallskunskap-23-p5","samhallskunskap-23-p6","samhallskunskap-23-p7","samhallskunskap-23-p8","samhallskunskap-23-p9","samhallskunskap-23-p10"]);
const civicsExpIds=['samhallskunskap-block-24','samhallskunskap-block-25','samhallskunskap-block-26'];
const civicsBlocks=bank.subjects.samhallskunskap.blocks;
const civicsQs=civicsBlocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
for(const [i,[grade,levels,replaced,added,questions]] of [[3,10,85,25,110],[5,8,69,19,88],[6,8,70,18,88]].entries()){
 const blocks=civicsBlocks.filter(b=>b.grade===grade);
 assert.deepEqual(blocks.slice(0,civicsOriginalIds[i].length).map(b=>b.id),civicsOriginalIds[i]);
 assert.equal(blocks[civicsOriginalIds[i].length].id,civicsExpIds[i]);
 assert.equal(blocks.length,levels);
 assert.equal(new Set(blocks.map(b=>b.title)).size,levels);
 const qs=blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
 assert.equal(qs.length,questions);
 assert.equal(new Set(qs.map(q=>conceptKey(q.question))).size,qs.length);
 assert.equal(qs.filter(q=>q.source==='new-authored-draft-2.33').length,replaced);
 assert.equal(qs.filter(q=>['new-authored-draft-2.33-addition','new-authored-draft-2.33-expansion'].includes(q.source)).length,added);
 for(const b of blocks){assert.equal(b.practiceQuestions.length,11);assert.equal(b.diagnostic.questions.length,0);assert.equal(b.lgr22Alignment.syllabusCode,'GRGRSAM01');for(const q of b.practiceQuestions){
 assert.equal(q.grade,grade);assert.equal(q.options.length,4);assert.equal(new Set(q.options.map(questionKey)).size,4);assert.equal(q.options[q.correctIndex],q.answer);assert(q.explanation.trim());assert.equal(q.lgr22ReviewStatus,'provisional_teacher_review_required');assert(!civicsOldQuestionIds.has(q.id));if(q.source==='new-authored-draft-2.33')assert(civicsOldQuestionIds.has(q.id.replace(/-r33$/,'')));}}
}
assert.equal(civicsQs.length,286);
assert.equal(new Set(civicsQs.map(q=>q.id)).size,286);
assert.equal(new Set(civicsQs.map(q=>questionKey(q.question))).size,286);
assert.deepEqual([0,1,2,3].map(i=>civicsQs.filter(q=>q.correctIndex===i).length),[72,72,71,71]);
const otherCivicsKeys=new Set(Object.entries(bank.subjects).filter(([sid])=>sid!=='samhallskunskap').flatMap(([,s])=>s.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions].map(q=>questionKey(q.question)))));
for(const q of civicsQs)assert(!otherCivicsKeys.has(questionKey(q.question)),q.question);

// Biology 2.34: eliminate repeated templates, preserve sound question IDs, balance options and append one level per grade.
const biologyOriginalIds=[["biologi-block-1","biologi-block-2","biologi-block-3","biologi-block-4","biologi-block-5","biologi-block-6","biologi-block-7","biologi-block-22","biologi-block-25","biologi-block-26"],["biologi-block-14","biologi-block-15","biologi-block-16","biologi-block-17","biologi-block-18","biologi-block-20","biologi-block-21","biologi-block-23"],["biologi-block-8","biologi-block-9","biologi-block-10","biologi-block-11","biologi-block-12","biologi-block-13","biologi-block-19","biologi-block-24"]];
const biologyOldIds=new Set(["biologi-1-p1","biologi-1-p2","biologi-1-p3","biologi-1-p4","biologi-1-p5","biologi-1-p6","biologi-1-p7","biologi-1-p8","biologi-1-p9","biologi-1-p10","biologi-2-p1","biologi-2-p2","biologi-2-p3","biologi-2-p4","biologi-2-p5","biologi-2-p6","biologi-2-p7","biologi-2-p8","biologi-2-p9","biologi-2-p10","biologi-3-p1","biologi-3-p2","biologi-3-p3","biologi-3-p4","biologi-3-p5","biologi-3-p6","biologi-3-p7","biologi-3-p8","biologi-3-p9","biologi-3-p10","biologi-4-p1","biologi-4-p2","biologi-4-p3","biologi-4-p4","biologi-4-p5","biologi-4-p6","biology-repeatfix-g3-1","biology-repeatfix-g3-2","biology-repeatfix-g3-3","biology-repeatfix-g3-4","biologi-5-p1","biologi-5-p2","biologi-5-p3","biologi-5-p4","biologi-5-p5","biologi-5-p6","biologi-5-p7","biologi-5-p8","biologi-5-p9","biologi-5-p10","biologi-6-p1","biologi-6-p2","biologi-6-p3","biologi-6-p4","biologi-6-p5","biologi-6-p6","biologi-6-p7","biologi-6-p8","biologi-6-p9","biologi-6-p10","biologi-7-p1","biologi-7-p2","biologi-7-p3","biologi-7-p4","biologi-7-p5","biologi-7-p6","biology-repeatfix-g3-5","biology-repeatfix-g3-6","biology-repeatfix-g3-7","biology-repeatfix-g3-8","bio6-v23-b1-q1","bio6-v23-b1-q2","bio6-v23-b1-q3","bio6-v23-b1-q4","bio6-v23-b1-q5","bio6-v23-b1-q6","bio6-v23-b1-q7","bio6-v23-b1-q8","bio6-v23-b1-q9","bio6-v23-b1-q10","bio6-v23-b2-q1","bio6-v23-b2-q2","bio6-v23-b2-q3","bio6-v23-b2-q4","bio6-v23-b2-q5","bio6-v23-b2-q6","bio6-v23-b2-q7","bio6-v23-b2-q8","bio6-v23-b2-q9","bio6-v23-b2-q10","bio6-v23-b3-q1","bio6-v23-b3-q2","bio6-v23-b3-q3","bio6-v23-b3-q4","bio6-v23-b3-q5","bio6-v23-b3-q6","bio6-v23-b3-q7","bio6-v23-b3-q8","bio6-v23-b3-q9","bio6-v23-b3-q10","bio6-v23-b4-q1","bio6-v23-b4-q2","bio6-v23-b4-q3","bio6-v23-b4-q4","bio6-v23-b4-q5","bio6-v23-b4-q6","bio6-v23-b4-q7","bio6-v23-b4-q8","bio6-v23-b4-q9","bio6-v23-b4-q10","bio6-v23-b5-q1","bio6-v23-b5-q2","bio6-v23-b5-q3","bio6-v23-b5-q4","bio6-v23-b5-q5","bio6-v23-b5-q6","bio6-v23-b5-q7","bio6-v23-b5-q8","bio6-v23-b5-q9","bio6-v23-b5-q10","bio6-v23-b6-q1","bio6-v23-b6-q2","bio6-v23-b6-q3","bio6-v23-b6-q4","bio6-v23-b6-q5","bio6-v23-b6-q6","bio6-v23-b6-q7","bio6-v23-b6-q8","bio6-v23-b6-q9","bio6-v23-b6-q10","biologi-14-p1","biologi-14-p2","biologi-14-p3","biologi-14-p4","biologi-14-p5","biologi-14-p6","biologi-14-p7","biologi-14-p8","biologi-14-p9","biologi-14-p10","biologi-15-p1","biologi-15-p2","biologi-15-p3","biologi-15-p4","biologi-15-p5","biologi-15-p6","biologi-15-p7","biologi-15-p8","biologi-15-p9","biologi-15-p10","biologi-16-p1","biologi-16-p2","biologi-16-p3","biologi-16-p4","biologi-16-p5","biologi-16-p6","biologi-16-p7","biologi-16-p8","biologi-16-p9","biologi-16-p10","biologi-17-p1","biologi-17-p2","biologi-17-p3","biologi-17-p4","biologi-17-p5","biologi-17-p6","biologi-17-p7","biologi-17-p8","biologi-17-p9","biologi-17-p10","biologi-18-p1","biologi-18-p2","biologi-18-p3","biologi-18-p4","biologi-18-p5","biologi-18-p6","biologi-18-p7","biologi-18-p8","biologi-18-p9","biologi-18-p10","bio6-v23-b7-q1","bio6-v23-b7-q2","bio6-v23-b7-q3","bio6-v23-b7-q4","bio6-v23-b7-q5","bio6-v23-b7-q6","bio6-v23-b7-q7","bio6-v23-b7-q8","bio6-v23-b7-q9","bio6-v23-b7-q10","biologi-20-p1","biologi-20-p2","biologi-20-p3","biologi-20-p4","biologi-20-p5","biologi-20-p6","biologi-20-p7","biologi-20-p8","biologi-20-p9","biologi-20-p10","biologi-21-p1","biologi-21-p2","biologi-21-p3","biologi-21-p4","biologi-21-p5","biologi-21-p6","biology-repeatfix-g5-1","biology-repeatfix-g5-2","biology-repeatfix-g5-3","biology-repeatfix-g5-4","biologi-22-p1","biologi-22-p2","biologi-22-p3","biologi-22-p4","biologi-22-p5","biologi-22-p6","biologi-22-p7","biologi-22-p8","biologi-22-p9","biologi-22-p10","biologi-23-p1","biologi-23-p2","biologi-23-p3","biologi-23-p4","biologi-23-p5","biologi-23-p6","biologi-23-p7","biologi-23-p8","biology-repeatfix-g5-5","biology-repeatfix-g5-6","bio6-v23-b8-q1","bio6-v23-b8-q2","bio6-v23-b8-q3","bio6-v23-b8-q4","bio6-v23-b8-q5","bio6-v23-b8-q6","bio6-v23-b8-q7","bio6-v23-b8-q8","bio6-v23-b8-q9","bio6-v23-b8-q10","biologi-25-p1","biologi-25-p2","biologi-25-p3","biologi-25-p4","biology-repeatfix-g3-9","biologi-25-p6","biologi-25-p7","biologi-25-p8","biology-repeatfix-g3-10","biology-repeatfix-g3-11","biologi-block-25-d5","biologi-26-p1","biologi-26-p2","biologi-26-p3","biologi-26-p4","biologi-26-p5","biologi-26-p6","biologi-26-p7","biologi-26-p8","biology-repeatfix-g3-12","biology-repeatfix-g3-13"]);
const biologyRetained=new Map([["biologi-1-p1","Vilken del av växten tar oftast upp vatten ur jorden?"],["biology-repeatfix-g3-1","Vad visar en enkel näringskedja?"],["biology-repeatfix-g3-2","Vilken organism är en nedbrytare?"],["biologi-5-p2","Vilken del av kroppen pumpar runt blodet?"],["biology-repeatfix-g3-8","Varför är det bra att tvätta händerna med tvål?"],["biologi-26-p3","Vad är skelettets uppgift?"],["biologi-26-p6","Vad gör immunförsvaret?"],["biology-repeatfix-g5-1","Hur skiljer sig en näringsväv från en näringskedja?"],["bio6-v23-b1-q1","Vad är en producent i ett ekosystem?"],["bio6-v23-b1-q2","Varför blir det oftast mindre energi tillgänglig högre upp i en näringskedja?"],["bio6-v23-b1-q3","Vad är skillnaden mellan en näringskedja och en näringsväv?"],["bio6-v23-b1-q4","Vad kan hända om en viktig pollinatör försvinner från ett område?"],["bio6-v23-b1-q5","Vilken faktor är abiotisk i en skog?"],["bio6-v23-b1-q6","Vad gör nedbrytare med döda löv?"],["bio6-v23-b1-q7","Vad betyder konkurrens mellan arter?"],["bio6-v23-b1-q9","Varför kan en toppredator påverka många andra arter?"],["bio6-v23-b2-q1","Vilken funktion har lungblåsorna?"],["bio6-v23-b2-q2","Vad gör hjärtats klaffar?"],["bio6-v23-b2-q3","Vilken uppgift har tunntarmen?"],["bio6-v23-b2-q4","Hur samarbetar muskler och skelett vid en rörelse?"],["bio6-v23-b2-q5","Vad är en nervimpuls?"],["bio6-v23-b2-q6","Vad händer ofta med pulsen när du springer?"],["bio6-v23-b2-q7","Vilken roll har njurarna?"],["bio6-v23-b2-q8","Vad är immunförsvarets uppgift?"],["bio6-v23-b2-q9","Varför är sömn viktig för ungdomar?"],["bio6-v23-b2-q10","Hur hjälper huden kroppen?"],["bio6-v23-b3-q1","Vilken funktion har cellmembranet?"],["bio6-v23-b3-q2","Vad gör cellkärnan i många av kroppens celler?"],["bio6-v23-b3-q3","Vad är en vävnad?"],["bio6-v23-b3-q5","Varför behöver celler syre vid cellandning?"],["bio6-v23-b3-q8","Vad skiljer en encellig organism från en flercellig?"],["bio6-v23-b3-q9","Varför måste celler kunna transportera ämnen genom membranet?"],["bio6-v23-b3-q10","Hur hänger celler, vävnader och organ ihop?"],["bio6-v23-b4-q3","Varför är syskon inte alltid genetiskt identiska?"],["bio6-v23-b4-q7","Hur kan en ärftlig egenskap föras vidare?"],["bio6-v23-b4-q8","Vad menas med miljöpåverkan på en egenskap?"],["bio6-v23-b5-q1","Vad innebär evolution?"],["bio6-v23-b5-q2","Vad beskriver naturligt urval?"],["bio6-v23-b5-q3","Varför kan kamouflage vara en fördel för en insekt?"],["bio6-v23-b5-q5","Hur kan fossiler ge kunskap om evolution?"],["bio6-v23-b5-q8","Varför kan en egenskap som är fördelaktig i en miljö vara mindre bra i en annan?"],["bio6-v23-b5-q9","Vad menas med gemensamt ursprung?"],["bio6-v23-b5-q10","Varför är variation viktig för naturligt urval?"],["bio6-v23-b6-q2","Varför behöver virus en värdcell?"],["bio6-v23-b6-q3","Vad är en jästsvamp?"],["bio6-v23-b6-q4","Varför hjälper vaccination mot vissa infektioner?"],["bio6-v23-b6-q5","Hur kan god ventilation minska risken för vissa luftvägsinfektioner?"],["bio6-v23-b6-q6","Vad är antibiotikaresistens?"],["bio6-v23-b6-q8","Vad gör mögel i naturen ofta?"],["bio6-v23-b6-q9","Vad menas med inkubationstid?"],["bio6-v23-b6-q10","Varför kan handtvätt minska smittspridning?"],["bio6-v23-b7-q1","Vad är ett hormon?"],["bio6-v23-b7-q2","Varför kan puberteten börja vid olika åldrar?"],["bio6-v23-b7-q6","Varför förändras rösten ofta under puberteten?"],["bio6-v23-b7-q9","Varför behöver tonåringar näringsrik mat?"],["bio6-v23-b8-q1","Vad är en hypotes?"],["bio6-v23-b8-q2","Varför ändrar man helst bara en undersökt faktor i taget?"],["bio6-v23-b8-q3","Varför upprepar forskare ofta mätningar?"],["bio6-v23-b8-q4","Vad bör en slutsats i ett experiment bygga på?"],["bio6-v23-b8-q5","Vad är en kontrollgrupp användbar till?"],["bio6-v23-b8-q7","Vad är en modell i naturvetenskap?"],["bio6-v23-b8-q8","Varför ska man skilja observation från tolkning?"],["bio6-v23-b8-q9","Vad gör ett mikroskop?"],["bio6-v23-b8-q10","Varför är det viktigt att redovisa även resultat som inte stödjer hypotesen?"]]);
const biologyExpIds=['biologi-block-27','biologi-block-28','biologi-block-29'];
const biologyBlocks=bank.subjects.biologi.blocks;
const biologyQs=biologyBlocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
for(const [i,[grade,levels,retained,replaced,added,questions]] of [[3,11,7,94,20,121],[5,9,1,79,19,99],[6,9,56,24,19,99]].entries()){
 const blocks=biologyBlocks.filter(b=>b.grade===grade);
 assert.deepEqual(blocks.slice(0,biologyOriginalIds[i].length).map(b=>b.id),biologyOriginalIds[i]);
 assert.equal(blocks[biologyOriginalIds[i].length].id,biologyExpIds[i]);
 assert.equal(blocks.length,levels);
 assert.equal(new Set(blocks.map(b=>b.title)).size,levels);
 const qs=blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
 assert.equal(qs.length,questions);
 assert.equal(new Set(qs.map(q=>conceptKey(q.question))).size,qs.length);
 assert.equal(qs.filter(q=>biologyRetained.has(q.id)).length,retained);
 assert.equal(qs.filter(q=>q.source==='new-authored-draft-2.34').length,replaced);
 assert.equal(qs.filter(q=>['new-authored-draft-2.34-addition','new-authored-draft-2.34-expansion'].includes(q.source)).length,added);
 for(const b of blocks){assert.equal(b.practiceQuestions.length,11);assert.equal(b.diagnostic.questions.length,0);assert.equal(b.lgr22Alignment.syllabusCode,'GRGRBIO01');
 const indices=[0,1,2,3].map(i=>b.practiceQuestions.filter(q=>q.correctIndex===i).length);assert(indices.every(n=>n===2||n===3));for(const q of b.practiceQuestions){
 assert.equal(q.grade,grade);assert.equal(q.options.length,4);assert.equal(new Set(q.options.map(questionKey)).size,4);assert.equal(q.options[q.correctIndex],q.answer);assert(q.explanation.trim());assert.equal(q.lgr22ReviewStatus,'provisional_teacher_review_required');
 if(biologyRetained.has(q.id))assert.equal(q.question,biologyRetained.get(q.id));else{assert(!biologyOldIds.has(q.id));if(q.source==='new-authored-draft-2.34')assert(biologyOldIds.has(q.id.replace(/-r34$/,'')));}}}
}
assert.equal(biologyQs.length,319);
assert.equal(new Set(biologyQs.map(q=>q.id)).size,319);
assert.deepEqual([0,1,2,3].map(i=>biologyQs.filter(q=>q.correctIndex===i).length),[80,80,80,79]);
const biologyNew=biologyQs.filter(q=>q.source?.startsWith('new-authored-draft-2.34'));
assert.equal(biologyNew.length,255);
assert.equal(new Set(biologyNew.map(q=>questionKey(q.question))).size,255);
const otherBiologyKeys=new Set(Object.entries(bank.subjects).flatMap(([sid,s])=>s.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions].filter(q=>sid!=='biologi'||!q.source?.startsWith('new-authored-draft-2.34')).map(q=>questionKey(q.question)))));
for(const q of biologyNew)assert(!otherBiologyKeys.has(questionKey(q.question)),q.question);

// Physics 2.35: grade-specific thematic levels, stable progress IDs, candidate diversity and answer balance.
const physicsOriginalIds=[["fysik-block-1","fysik-block-2","fysik-block-3","fysik-block-4","fysik-block-5","fysik-block-6","fysik-block-21","fysik-block-22","fysik-block-23"],["fysik-block-7","fysik-block-8","fysik-block-9","fysik-block-10","fysik-block-11","fysik-block-12","fysik-block-13"],["fysik-block-14","fysik-block-15","fysik-block-16","fysik-block-17","fysik-block-18","fysik-block-19","fysik-block-20"]];
const physicsOldIds=new Set(["fysik-1-p1","fysik-1-p2","fysik-1-p3","fysik-1-p4","fysik-1-p5","fysik-1-p6","fysik-1-p7","fysik-1-p8","fysik-1-p9","fysik-1-p10","fysik-2-p1","fysik-2-p2","fysik-2-p3","fysik-2-p4","fysik-2-p5","fysik-2-p6","fysik-2-p7","fysik-2-p8","fysik-2-p9","fysik-2-p10","fysik-3-p1","fysik-3-p2","fysik-3-p3","fysik-3-p4","fysik-3-p5","fysik-3-p6","fysik-3-p7","fysik-3-p8","fysik-3-p9","fysik-3-p10","fysik-4-p1","fysik-4-p2","fysik-4-p3","fysik-4-p4","fysik-4-p5","fysik-4-p6","fysik-4-p7","fysik-4-p8","fysik-4-p9","fysik-4-p10","fysik-5-p1","fysik-5-p2","fysik-5-p3","fysik-5-p4","fysik-5-p5","fysik-5-p6","fysik-5-p7","fysik-5-p8","fysik-5-p9","fysik-5-p10","fysik-6-p1","fysik-6-p2","fysik-6-p3","fysik-6-p4","fysik-6-p5","fysik-6-p6","fysik-6-p7","fysik-6-p8","fysik-6-p9","fysik-6-p10","fysik-7-p1","fysik-7-p2","fysik-7-p3","fysik-7-p4","fysik-7-p5","fysik-7-p6","fysik-7-p7","fysik-7-p8","fysik-7-p9","fysik-7-p10","fysik-8-p1","fysik-8-p2","fysik-8-p3","fysik-8-p4","fysik-8-p5","fysik-8-p6","fysik-8-p7","fysik-8-p8","fysik-8-p9","fysik-8-p10","fysik-9-p1","fysik-9-p2","fysik-9-p3","fysik-9-p4","fysik-9-p5","fysik-9-p6","fysik-9-p7","fysik-9-p8","fysik-9-p9","fysik-9-p10","fysik-10-p1","fysik-10-p2","fysik-10-p3","fysik-10-p4","fysik-10-p5","fysik-10-p6","fysik-10-p7","fysik-10-p8","fysik-10-p9","fysik-10-p10","fysik-11-p1","fysik-11-p2","fysik-11-p3","fysik-11-p4","fysik-11-p5","fysik-11-p6","fysik-11-p7","fysik-11-p8","fysik-11-p9","fysik-11-p10","fysik-12-p1","fysik-12-p2","fysik-12-p3","fysik-12-p4","fysik-12-p5","fysik-12-p6","fysik-12-p7","fysik-12-p8","fysik-12-p9","fysik-12-p10","fysik-13-p1","fysik-13-p2","fysik-13-p3","fysik-13-p4","fysik-13-p5","fysik-13-p6","fysik-13-p7","fysik-13-p8","fysik-13-p9","fysik-13-p10","fysik-14-p1","fysik-14-p2","fysik-14-p3","fysik-14-p4","fysik-14-p5","fysik-14-p6","fysik-14-p7","fysik-14-p8","fysik-14-p9","fysik-14-p10","fysik-15-p1","fysik-15-p2","fysik-15-p3","fysik-15-p4","fysik-15-p5","fysik-15-p6","fysik-15-p7","fysik-15-p8","fysik-15-p9","fysik-15-p10","fysik-16-p1","fysik-16-p2","fysik-16-p3","fysik-16-p4","fysik-16-p5","fysik-16-p6","fysik-16-p7","fysik-16-p8","fysik-16-p9","fysik-16-p10","fysik-17-p1","fysik-17-p2","fysik-17-p3","fysik-17-p4","fysik-17-p5","fysik-17-p6","fysik-17-p7","fysik-17-p8","fysik-17-p9","fysik-17-p10","fysik-18-p1","fysik-18-p2","fysik-18-p3","fysik-18-p4","fysik-18-p5","fysik-18-p6","fysik-18-p7","fysik-18-p8","fysik-18-p9","fysik-18-p10","fysik-19-p1","fysik-19-p2","fysik-19-p3","fysik-19-p4","fysik-19-p5","fysik-19-p6","fysik-19-p7","fysik-20-p1","fysik-20-p2","fysik-20-p3","fysik-20-p4","fysik-20-p5","fysik-20-p6","fysik-20-p7","fysik-20-p8","fysik-20-p9","fysik-20-p10","fysik-21-p1","fysik-21-p2","fysik-21-p3","fysik-21-p4","fysik-21-p5","fysik-21-p6","fysik-21-p7","fysik-21-p8","fysik-22-p1","fysik-22-p2","fysik-22-p3","fysik-22-p4","fysik-22-p5","fysik-22-p6","fysik-22-p7","fysik-22-p8","fysik-23-p1","fysik-23-p2","fysik-23-p3","fysik-23-p4","fysik-23-p5","fysik-23-p6","fysik-23-p7","fysik-23-p8"]);
const physicsOldKeys=new Set(["Vilken energikälla kommer från solen?","Vad gör tyngdkraften med en boll som släpps?","Vilket material leder vanligtvis elektricitet bäst?","Vad händer med en skugga när ett föremål flyttas närmare en lampa?","Vilken energiform har en boll som rullar?","Vilken kraft bromsar en cykel när du använder bromsen?","Varför sprids ljud inte genom ett helt tomt vakuum?","Vad beskriver elektrisk effekt?","Vad händer med trycket om samma kraft fördelas över större yta?","Vad händer med en metallstav när den värms upp?","Vilket begrepp passar beskrivningen: En påverkan som kan ändra rörelse eller form kallas en ….","Du ska förklara detta för en klasskamrat: En påverkan som kan ändra rörelse eller form kallas en … Vilket begrepp menas?","Vilket ämnesord beskriver följande? En påverkan som kan ändra rörelse eller form kallas en …","Välj rätt begrepp. En påverkan som kan ändra rörelse eller form kallas en …","Vilket ord hör ihop med beskrivningen? En påverkan som kan ändra rörelse eller form kallas en …","Vilket begrepp passar beskrivningen: Motstånd när ytor glider mot varandra kallas ….","Du ska förklara detta för en klasskamrat: Motstånd när ytor glider mot varandra kallas … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Motstånd när ytor glider mot varandra kallas …","Välj rätt begrepp. Motstånd när ytor glider mot varandra kallas …","Vilket ord hör ihop med beskrivningen? Motstånd när ytor glider mot varandra kallas …","Vilket begrepp passar beskrivningen: Vibrationer som vi kan höra kallas ….","Du ska förklara detta för en klasskamrat: Vibrationer som vi kan höra kallas … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Vibrationer som vi kan höra kallas …","Välj rätt begrepp. Vibrationer som vi kan höra kallas …","Vilket ord hör ihop med beskrivningen? Vibrationer som vi kan höra kallas …","Vilket begrepp passar beskrivningen: Det som gör att vi kan se föremål när det når ögat är ….","Du ska förklara detta för en klasskamrat: Det som gör att vi kan se föremål när det når ögat är … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Det som gör att vi kan se föremål när det når ögat är …","Välj rätt begrepp. Det som gör att vi kan se föremål när det når ögat är …","Vilket ord hör ihop med beskrivningen? Det som gör att vi kan se föremål när det når ögat är …","Vilket begrepp passar beskrivningen: Om ljus blockeras av ett föremål kan det bildas en ….","Du ska förklara detta för en klasskamrat: Om ljus blockeras av ett föremål kan det bildas en … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Om ljus blockeras av ett föremål kan det bildas en …","Välj rätt begrepp. Om ljus blockeras av ett föremål kan det bildas en …","Vilket ord hör ihop med beskrivningen? Om ljus blockeras av ett föremål kan det bildas en …","Vilket begrepp passar beskrivningen: Hur varmt eller kallt något är mäts som ….","Du ska förklara detta för en klasskamrat: Hur varmt eller kallt något är mäts som … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Hur varmt eller kallt något är mäts som …","Välj rätt begrepp. Hur varmt eller kallt något är mäts som …","Vilket ord hör ihop med beskrivningen? Hur varmt eller kallt något är mäts som …","Vilket begrepp passar beskrivningen: Ett material som bromsar värmeöverföring används som ….","Du ska förklara detta för en klasskamrat: Ett material som bromsar värmeöverföring används som … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Ett material som bromsar värmeöverföring används som …","Välj rätt begrepp. Ett material som bromsar värmeöverföring används som …","Vilket ord hör ihop med beskrivningen? Ett material som bromsar värmeöverföring används som …","Vilket begrepp passar beskrivningen: En komponent som kan lagra kemisk energi och ge elektrisk energi är ett ….","Du ska förklara detta för en klasskamrat: En komponent som kan lagra kemisk energi och ge elektrisk energi är ett … Vilket begrepp menas?","Vilket ämnesord beskriver följande? En komponent som kan lagra kemisk energi och ge elektrisk energi är ett …","Välj rätt begrepp. En komponent som kan lagra kemisk energi och ge elektrisk energi är ett …","Vilket ord hör ihop med beskrivningen? En komponent som kan lagra kemisk energi och ge elektrisk energi är ett …","Vilket begrepp passar beskrivningen: Förmågan att utföra arbete eller orsaka förändring kallas ….","Du ska förklara detta för en klasskamrat: Förmågan att utföra arbete eller orsaka förändring kallas … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Förmågan att utföra arbete eller orsaka förändring kallas …","Välj rätt begrepp. Förmågan att utföra arbete eller orsaka förändring kallas …","Vilket ord hör ihop med beskrivningen? Förmågan att utföra arbete eller orsaka förändring kallas …","Vilket begrepp beskrivs? En påverkan som kan ändra rörelse eller form kallas en …","Vilket begrepp beskrivs? Motstånd när ytor glider mot varandra kallas …","Vilket begrepp beskrivs? Vibrationer som vi kan höra kallas …","Vilket begrepp beskrivs? Det som gör att vi kan se föremål när det når ögat är …","Vilket begrepp beskrivs? Om ljus blockeras av ett föremål kan det bildas en …","Vilken kraft gör att saker faller mot marken?","Vilken energiomvandling sker i en tänd ficklampa?","Vilken kraft bromsar en cykel när du använder bromsen?","Vilken energiform har en boll som rullar?","Varför hörs ett ljud inte genom ett helt tomt vakuum?","Varför sprids ljud inte genom ett helt tomt vakuum?","Vad gör tyngdkraften med en boll som släpps?","Vilket material leder vanligtvis elektricitet bäst?","Vad är en skugga?","Vad beskriver elektrisk effekt?","Vad händer med trycket om samma kraft fördelas över större yta?","Vad händer med en metallstav när den värms upp?","Vilket begrepp passar beskrivningen: När elektrisk energi blir ljus och värme sker en ….","Du ska förklara detta för en klasskamrat: När elektrisk energi blir ljus och värme sker en … Vilket begrepp menas?","Vilket ämnesord beskriver följande? När elektrisk energi blir ljus och värme sker en …","Välj rätt begrepp. När elektrisk energi blir ljus och värme sker en …","Vilket ord hör ihop med beskrivningen? När elektrisk energi blir ljus och värme sker en …","Vilket begrepp passar beskrivningen: En sluten väg som elektrisk ström kan gå i är en ….","Du ska förklara detta för en klasskamrat: En sluten väg som elektrisk ström kan gå i är en … Vilket begrepp menas?","Vilket ämnesord beskriver följande? En sluten väg som elektrisk ström kan gå i är en …","Välj rätt begrepp. En sluten väg som elektrisk ström kan gå i är en …","Vilket ord hör ihop med beskrivningen? En sluten väg som elektrisk ström kan gå i är en …","Vilket begrepp passar beskrivningen: Ett material som lätt släpper igenom elektrisk ström är en ….","Du ska förklara detta för en klasskamrat: Ett material som lätt släpper igenom elektrisk ström är en … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Ett material som lätt släpper igenom elektrisk ström är en …","Välj rätt begrepp. Ett material som lätt släpper igenom elektrisk ström är en …","Vilket ord hör ihop med beskrivningen? Ett material som lätt släpper igenom elektrisk ström är en …","Vilket begrepp passar beskrivningen: Ett material som bromsar elektrisk ström kallas ….","Du ska förklara detta för en klasskamrat: Ett material som bromsar elektrisk ström kallas … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Ett material som bromsar elektrisk ström kallas …","Välj rätt begrepp. Ett material som bromsar elektrisk ström kallas …","Vilket ord hör ihop med beskrivningen? Ett material som bromsar elektrisk ström kallas …","Vilket begrepp passar beskrivningen: När ljus studsar mot en yta sker ….","Du ska förklara detta för en klasskamrat: När ljus studsar mot en yta sker … Vilket begrepp menas?","Vilket ämnesord beskriver följande? När ljus studsar mot en yta sker …","Välj rätt begrepp. När ljus studsar mot en yta sker …","Vilket ord hör ihop med beskrivningen? När ljus studsar mot en yta sker …","Vilket begrepp passar beskrivningen: Ljud sprids genom svängningar i ett material som en ….","Du ska förklara detta för en klasskamrat: Ljud sprids genom svängningar i ett material som en … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Ljud sprids genom svängningar i ett material som en …","Välj rätt begrepp. Ljud sprids genom svängningar i ett material som en …","Vilket ord hör ihop med beskrivningen? Ljud sprids genom svängningar i ett material som en …","Vilket begrepp passar beskrivningen: Kraften som drar föremål mot jorden kallas ….","Du ska förklara detta för en klasskamrat: Kraften som drar föremål mot jorden kallas … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Kraften som drar föremål mot jorden kallas …","Välj rätt begrepp. Kraften som drar föremål mot jorden kallas …","Vilket ord hör ihop med beskrivningen? Kraften som drar föremål mot jorden kallas …","Vilket begrepp passar beskrivningen: Sol, vind och vatten kan ge ….","Du ska förklara detta för en klasskamrat: Sol, vind och vatten kan ge … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Sol, vind och vatten kan ge …","Välj rätt begrepp. Sol, vind och vatten kan ge …","Vilket ord hör ihop med beskrivningen? Sol, vind och vatten kan ge …","Vilket begrepp passar beskrivningen: En vanlig enhet för temperatur i Sverige är grader ….","Du ska förklara detta för en klasskamrat: En vanlig enhet för temperatur i Sverige är grader … Vilket begrepp menas?","Vilket ämnesord beskriver följande? En vanlig enhet för temperatur i Sverige är grader …","Välj rätt begrepp. En vanlig enhet för temperatur i Sverige är grader …","Vilket ord hör ihop med beskrivningen? En vanlig enhet för temperatur i Sverige är grader …","Vilket begrepp passar beskrivningen: En enkel maskin som kan ge kraftfördel är en ….","Du ska förklara detta för en klasskamrat: En enkel maskin som kan ge kraftfördel är en … Vilket begrepp menas?","Vilket ämnesord beskriver följande? En enkel maskin som kan ge kraftfördel är en …","Välj rätt begrepp. En enkel maskin som kan ge kraftfördel är en …","Vilket ord hör ihop med beskrivningen? En enkel maskin som kan ge kraftfördel är en …","Vilket begrepp beskrivs? När elektrisk energi blir ljus och värme sker en …","Vilket begrepp beskrivs? En sluten väg som elektrisk ström kan gå i är en …","Vilket begrepp beskrivs? Ett material som lätt släpper igenom elektrisk ström är en …","Vilket begrepp beskrivs? Ett material som bromsar elektrisk ström kallas …","Vilket begrepp beskrivs? När ljus studsar mot en yta sker …","Vilket begrepp beskrivs? Ljud sprids genom svängningar i ett material som en …","Vilket begrepp beskrivs? Kraften som drar föremål mot jorden kallas …","Vilket begrepp beskrivs? Sol, vind och vatten kan ge …","Vad mäts elektrisk ström i?","Varför blir det värme i en elektrisk ledning när stor ström går genom den?","Vad beskriver elektrisk effekt?","Vad händer med trycket om samma kraft fördelas över en större yta?","Vad händer med trycket om samma kraft fördelas över större yta?","Vad gör tyngdkraften med en boll som släpps?","Vilket material leder vanligtvis elektricitet bäst?","Vad är en skugga?","Vilken energiform har en boll som rullar?","Vilken kraft bromsar en cykel när du använder bromsen?","Varför sprids ljud inte genom ett helt tomt vakuum?","Vilket begrepp passar beskrivningen: Den elektriska potentialskillnaden mellan två punkter mäts i ….","Du ska förklara detta för en klasskamrat: Den elektriska potentialskillnaden mellan två punkter mäts i … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Den elektriska potentialskillnaden mellan två punkter mäts i …","Välj rätt begrepp. Den elektriska potentialskillnaden mellan två punkter mäts i …","Vilket ord hör ihop med beskrivningen? Den elektriska potentialskillnaden mellan två punkter mäts i …","Vilket begrepp passar beskrivningen: Hur mycket elektrisk laddning som passerar per sekund mäts i ….","Du ska förklara detta för en klasskamrat: Hur mycket elektrisk laddning som passerar per sekund mäts i … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Hur mycket elektrisk laddning som passerar per sekund mäts i …","Välj rätt begrepp. Hur mycket elektrisk laddning som passerar per sekund mäts i …","Vilket ord hör ihop med beskrivningen? Hur mycket elektrisk laddning som passerar per sekund mäts i …","Vilket begrepp passar beskrivningen: Motstånd mot elektrisk ström mäts i ….","Du ska förklara detta för en klasskamrat: Motstånd mot elektrisk ström mäts i … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Motstånd mot elektrisk ström mäts i …","Välj rätt begrepp. Motstånd mot elektrisk ström mäts i …","Vilket ord hör ihop med beskrivningen? Motstånd mot elektrisk ström mäts i …","Vilket begrepp passar beskrivningen: Hur snabbt energi omvandlas mäts som ….","Du ska förklara detta för en klasskamrat: Hur snabbt energi omvandlas mäts som … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Hur snabbt energi omvandlas mäts som …","Välj rätt begrepp. Hur snabbt energi omvandlas mäts som …","Vilket ord hör ihop med beskrivningen? Hur snabbt energi omvandlas mäts som …","Vilket begrepp passar beskrivningen: Energi som ett föremål har på grund av sin rörelse kallas ….","Du ska förklara detta för en klasskamrat: Energi som ett föremål har på grund av sin rörelse kallas … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Energi som ett föremål har på grund av sin rörelse kallas …","Välj rätt begrepp. Energi som ett föremål har på grund av sin rörelse kallas …","Vilket ord hör ihop med beskrivningen? Energi som ett föremål har på grund av sin rörelse kallas …","Vilket begrepp passar beskrivningen: Energi som beror på position, exempelvis höjd, kallas ….","Du ska förklara detta för en klasskamrat: Energi som beror på position, exempelvis höjd, kallas … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Energi som beror på position, exempelvis höjd, kallas …","Välj rätt begrepp. Energi som beror på position, exempelvis höjd, kallas …","Vilket ord hör ihop med beskrivningen? Energi som beror på position, exempelvis höjd, kallas …","Vilket begrepp passar beskrivningen: Energi som överförs genom elektromagnetiska vågor kan kallas ….","Du ska förklara detta för en klasskamrat: Energi som överförs genom elektromagnetiska vågor kan kallas … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Energi som överförs genom elektromagnetiska vågor kan kallas …","Välj rätt begrepp. Energi som överförs genom elektromagnetiska vågor kan kallas …","Vilket ord hör ihop med beskrivningen? Energi som överförs genom elektromagnetiska vågor kan kallas …","Vilket begrepp beskrivs? Den elektriska potentialskillnaden mellan två punkter mäts i …","Vilket begrepp beskrivs? Hur mycket elektrisk laddning som passerar per sekund mäts i …","Vilket begrepp beskrivs? Motstånd mot elektrisk ström mäts i …","Vilket begrepp beskrivs? Hur snabbt energi omvandlas mäts som …","En forskare får ett resultat som inte stämmer med hypotesen. Vad är ett bra nästa steg?","Vilket begrepp passar beskrivningen: Antalet svängningar per sekund mäts som ….","Du ska förklara detta för en klasskamrat: Antalet svängningar per sekund mäts som … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Antalet svängningar per sekund mäts som …","Välj rätt begrepp. Antalet svängningar per sekund mäts som …","Vilket ord hör ihop med beskrivningen? Antalet svängningar per sekund mäts som …","Vilket begrepp beskrivs? Antalet svängningar per sekund mäts som …","Två lampor kopplas parallellt till ett batteri. Vad gäller vanligtvis om en lampa går sönder?","Två lampor är parallellkopplade. En går sönder. Vad händer oftast?","Vad händer med en metallstav när den värms upp?","Vilket begrepp passar beskrivningen: Avståndet mellan två likadana punkter på en våg kallas ….","Du ska förklara detta för en klasskamrat: Avståndet mellan två likadana punkter på en våg kallas … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Avståndet mellan två likadana punkter på en våg kallas …","Välj rätt begrepp. Avståndet mellan två likadana punkter på en våg kallas …","Vilket ord hör ihop med beskrivningen? Avståndet mellan två likadana punkter på en våg kallas …","Vilket begrepp passar beskrivningen: Massa per volym beskriver ett ämnes ….","Du ska förklara detta för en klasskamrat: Massa per volym beskriver ett ämnes … Vilket begrepp menas?","Vad är en skugga?","Två lampor är parallellkopplade. En går sönder. Vad händer oftast?","Vilket begrepp passar beskrivningen: Föremål som kan dra till sig vissa metaller kallas en ….","Du ska förklara detta för en klasskamrat: Föremål som kan dra till sig vissa metaller kallas en … Vilket begrepp menas?","Vilket ämnesord beskriver följande? Föremål som kan dra till sig vissa metaller kallas en …","Välj rätt begrepp. Föremål som kan dra till sig vissa metaller kallas en …","Vilket ord hör ihop med beskrivningen? Föremål som kan dra till sig vissa metaller kallas en …","Vilket begrepp beskrivs? Föremål som kan dra till sig vissa metaller kallas en …","Vilken kraft drar föremål mot jorden?","Vad är friktion?","Vilken energi har en boll som rör sig?","Vad mäts temperatur i vanligtvis i Sverige?","Vad kan bildas när ljus blockeras av ett ogenomskinligt föremål?","Vad behövs för en enkel elektrisk krets att leda ström?","Vilken enhet används för strömstyrka?","Vad händer med energin i en lampa?","Vad orsakar dag och natt på jorden?","Vilken stjärna är närmast jorden?","Hur sprids ljud i luft?","Vad är reflektion av ljus?","Varför ser månen ljus ut på natten?","Vad är en planet?","Vad händer ofta med ljudstyrkan längre från ljudkällan?","Vilket material leder ofta värme bättre?"].map(questionKey));
const physicsRetained=new Map([["fysik-1-p2",["Vad gör tyngdkraften med en boll som släpps?","Drar den mot marken"]],["fysik-7-p1",["Vilken kraft gör att saker faller mot marken?","Tyngdkraft"]],["fysik-7-p3",["Vilken kraft bromsar en cykel när du använder bromsen?","Friktion"]],["fysik-7-p4",["Vilken energiform har en boll som rullar?","Rörelseenergi"]],["fysik-8-p2",["Vad händer med en metallstav när den värms upp?","Den utvidgas vanligtvis"]],["fysik-14-p3",["Vad beskriver elektrisk effekt?","Hur snabbt energi används eller omvandlas"]],["fysik-15-p1",["Varför sprids ljud inte genom ett helt tomt vakuum?","Ljud behöver ett material att spridas genom"]],["fysik-19-p1",["En forskare får ett resultat som inte stämmer med hypotesen. Vad är ett bra nästa steg?","Redovisa resultatet, kontrollera metoden och pröva igen vid behov"]],["fysik-20-p1",["Två lampor kopplas parallellt till ett batteri. Vad gäller vanligtvis om en lampa går sönder?","Den andra kan fortsätta lysa"]],["fysik-22-p8",["Vad händer med energin i en lampa?","Elektrisk energi omvandlas bland annat till ljus och värme"]],["fysik-23-p1",["Vad orsakar dag och natt på jorden?","Jorden roterar runt sin axel"]],["fysik-23-p2",["Vilken stjärna är närmast jorden?","Solen"]],["fysik-23-p5",["Varför ser månen ljus ut på natten?","Den reflekterar solljus"]]]);
const physicsBlocks=bank.subjects.fysik.blocks;
const physicsQs=physicsBlocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]);
for(const [i,[grade,levels,kept,replaced,added,total]] of [[3,10,5,79,26,110],[5,8,4,66,18,88],[6,8,4,63,21,88]].entries()){
 const blocks=physicsBlocks.filter(b=>b.grade===grade);
 assert.deepEqual(blocks.slice(0,-1).map(b=>b.id),physicsOriginalIds[i]);
 assert.equal(blocks.at(-1).id,'fysik-block-'+(24+i));
 assert.equal(blocks.length,levels);
 assert.equal(new Set(blocks.map(b=>b.title)).size,levels);
 const qs=blocks.flatMap(b=>b.practiceQuestions);
 assert.equal(qs.length,total);
 assert.equal(new Set(qs.map(q=>conceptKey(q.question))).size,qs.length);
 assert.equal(qs.filter(q=>physicsRetained.has(q.id)).length,kept);
 assert.equal(qs.filter(q=>q.source==='new-authored-draft-2.35').length,replaced);
 assert.equal(qs.filter(q=>['new-authored-draft-2.35-addition','new-authored-draft-2.35-expansion'].includes(q.source)).length,added);
 for(const b of blocks){
  assert.equal(b.practiceQuestions.length,11);assert.equal(b.diagnostic.questions.length,0);
  assert.equal(b.lgr22Alignment.syllabusCode,'GRGRFYS01');assert.equal(b.lgr22Alignment.gradeBand,grade===3?'1–3':'4–6');
  const indices=[0,1,2,3].map(i=>b.practiceQuestions.filter(q=>q.correctIndex===i).length);assert(indices.every(n=>n===2||n===3));
  for(const q of b.practiceQuestions){
   assert.equal(q.grade,grade);assert.equal(q.options.length,4);assert.equal(new Set(q.options.map(questionKey)).size,4);
   assert.equal(q.options[q.correctIndex],q.answer);assert(q.explanation.trim());assert.equal(q.lgr22ReviewStatus,'provisional_teacher_review_required');
   if(physicsRetained.has(q.id))assert.deepEqual([q.question,q.answer],physicsRetained.get(q.id));
   else{assert(!physicsOldIds.has(q.id));if(q.source==='new-authored-draft-2.35')assert(physicsOldIds.has(q.id.replace(/-r35$/,'')));assert(!physicsOldKeys.has(questionKey(q.question)),q.question);}
  }
 }
}
assert.equal(physicsQs.length,286);assert.equal(new Set(physicsQs.map(q=>q.id)).size,286);
assert.deepEqual([0,1,2,3].map(i=>physicsQs.filter(q=>q.correctIndex===i).length),[72,72,71,71]);
const physicsNew=physicsQs.filter(q=>q.source?.startsWith('new-authored-draft-2.35'));
assert.equal(physicsNew.length,273);assert.equal(new Set(physicsNew.map(q=>questionKey(q.question))).size,273);
const otherPhysicsKeys=new Set(Object.entries(bank.subjects).flatMap(([sid,s])=>s.blocks.flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions].filter(q=>sid!=='fysik'||!q.source?.startsWith('new-authored-draft-2.35')).map(q=>questionKey(q.question)))));
for(const q of physicsNew)assert(!otherPhysicsKeys.has(questionKey(q.question)),q.question);

async function boot(file,stored=null){
 const nodes=new Map(),storage=new Map(stored?[['aventyrsakademin-block-v1',JSON.stringify(stored)]]:[]),timers=new Map();let sequence=0;
 class Node {
  constructor(id){this.id=id;this.className='';this.textContent='';this.style={};this.value='';this.disabled=false;this.children=[];this.classList={contains:c=>this.className.split(/\s+/).includes(c),toggle:(c,force)=>{const on=force??!this.classList.contains(c);this.classList[on?'add':'remove'](c);return on},add:c=>{if(!this.classList.contains(c))this.className+=' '+c},remove:c=>{this.className=this.className.split(/\s+/).filter(x=>x!==c).join(' ')}}}
  set innerHTML(html){this.html=html;this.children=[...html.matchAll(/<button\b([^>]*)>/g)].map(([,attrs])=>{let n=new Node('button');n.className=attrs.match(/class="([^"]*)"/)?.[1]||'';n.dataset={};for(const [,k,v] of attrs.matchAll(/data-([\w-]+)="([^"]*)"/g))n.dataset[k]=v;n.disabled=/\bdisabled\b/.test(attrs);return n})}
  get innerHTML(){return this.html||''}
  scrollIntoView(opts){this.scrolled=opts}
  click(){if(!this.disabled)this.onclick?.()}
 }
 const document={getElementById(id){if(!nodes.has(id))nodes.set(id,new Node(id));return nodes.get(id)},querySelectorAll(sel){const all=[...nodes.values()].flatMap(n=>n.children);if(sel==='.answer')return all.filter(n=>n.classList.contains('answer'));const k=sel.match(/\[data-([\w-]+)\]/)?.[1];return all.filter(n=>k in n.dataset&&(!sel.includes(':not(:disabled)')||!n.disabled))}};
 const context=vm.createContext({document,localStorage:{getItem:k=>storage.get(k)||null,setItem:(k,v)=>storage.set(k,v)},fetch:async()=>({ok:true,json:async()=>JSON.parse(JSON.stringify(bank))}),navigator:{},window:{addEventListener(){}},confirm:()=>true,console,setTimeout:(fn,delay)=>{timers.set(++sequence,{fn,delay});return sequence},clearTimeout:id=>timers.delete(id)});
 const js=fs.readFileSync(file,'utf8').match(/<script>([\s\S]*)<\/script>/)[1];
 vm.runInContext(js.replace(/\ninit\(\);/,'\nthis.ready=init();'),context);await context.ready;
 const run=code=>vm.runInContext(code,context);
 assert.equal(run("!!currentQuestion"),true,document.getElementById('feedback').textContent);
 return {run,nodes,storage,timers,click:(selector)=>document.querySelectorAll(selector)[0]?.click(),answer:(ok=true)=>run('gradeAnswer('+(ok?'currentQuestion.correctIndex':'(currentQuestion.correctIndex+1)%4')+',diagMode)'),node:id=>document.getElementById(id),tick:()=>{const pending=[...timers.values()];timers.clear();for(const t of pending)t.fn()},state:()=>JSON.parse(run('JSON.stringify(data)'))};
}


(async()=>{
 const t=await boot(path.join(appDir,'index.html')),r=t.run;
 const active=()=>r('data.active'),idx=()=>r('progress().questionIndex'),total=()=>r('player().total'),hidden=()=>t.node('diagnostic').classList.contains('hidden');

// A saved Swedish level may contain retired source questions. Keep the entire
// in-progress snapshot, earned stars and historical answers rather than regrading.
 const oldSaved=await boot(path.join(appDir,'index.html')),or=oldSaved.run;
 or("data.active='9';data.subject='svenska';renderAll();showQuestion();progress().questionIndex=1;player().stars=7;player().total=9;player().correct=7");
 const snapshot=oldSaved.state();
 const legacyQ={"question":"Du ska förklara detta för en klasskamrat: Textens titel kallas ofta … Vilket begrepp menas?","answer":"rubrik","options":["stycke","rubrik","slut","dialog"],"correctIndex":1,"explanation":"Rätt begrepp: rubrik. Textens titel kallas ofta …","grade":3,"difficulty":1,"reviewStatus":"awaiting_teacher_review","source":"existing-app-bank","id":"svenska-1-p9","lgr22Focus":"Läsa och skriva","lgr22ReviewStatus":"provisional_teacher_review_required"};
 snapshot.profiles['9'].progress.svenska.questionSet.questions[1]=legacyQ;
 snapshot.profiles['9'].progress.svenska.history.push({id:legacyQ.id,textKey:questionKey(legacyQ.question),ok:true,answer:legacyQ.answer,sourceTopic:'Läsförståelse och text'});
 const oldReloaded=await boot(path.join(appDir,'index.html'),snapshot);
 assert.equal(oldReloaded.run('currentQuestion.question'),legacyQ.question);
 assert.equal(oldReloaded.run('currentQuestion.answer'),legacyQ.answer);
 assert.equal(oldReloaded.run('progress().questionIndex'),1);
 assert.equal(oldReloaded.run('player().stars'),7);
 assert.deepEqual(oldReloaded.state().profiles['9'].progress.svenska.history,snapshot.profiles['9'].progress.svenska.history);
 assert.deepEqual(oldReloaded.state().profiles['9'].progress.svenska.questionSet,snapshot.profiles['9'].progress.svenska.questionSet);


// Legacy geography session survives the refresh without losing stars, history or snapshot.
 const oldGeo=await boot(path.join(appDir,'index.html')),ogr=oldGeo.run;
 ogr("data.active='9';data.subject='geografi';renderAll();showQuestion();progress().questionIndex=1;player().stars=8;player().total=10;player().correct=8");
 const geoSnapshot=oldGeo.state();
 const legacyGeo={"question":"Vilket ämnesord beskriver följande? En förenklad bild av ett område uppifrån är en …","answer":"karta","options":["kalender","tabell","karta","berättelse"],"correctIndex":2,"explanation":"Rätt begrepp: karta. En förenklad bild av ett område uppifrån är en …","grade":3,"difficulty":1,"reviewStatus":"awaiting_teacher_review","source":"existing-app-bank","id":"geografi-2-p7","lgr22Focus":"Kartor, geografiska objekt och rumsliga samband","lgr22ReviewStatus":"provisional_teacher_review_required"};
 geoSnapshot.profiles['9'].progress.geografi.questionSet.questions[1]=legacyGeo;
 geoSnapshot.profiles['9'].progress.geografi.history.push({id:legacyGeo.id,textKey:questionKey(legacyGeo.question),ok:true,answer:legacyGeo.answer,sourceTopic:'Kartor och rumsliga samband'});
 const geoReload=await boot(path.join(appDir,'index.html'),geoSnapshot);
 assert.equal(geoReload.run('currentQuestion.question'),legacyGeo.question);
 assert.equal(geoReload.run('currentQuestion.answer'),legacyGeo.answer);
 assert.equal(geoReload.run('progress().questionIndex'),1);
 assert.equal(geoReload.run('player().stars'),8);
 assert.deepEqual(geoReload.state().profiles['9'].progress.geografi.history,geoSnapshot.profiles['9'].progress.geografi.history);
 assert.deepEqual(geoReload.state().profiles['9'].progress.geografi.questionSet,geoSnapshot.profiles['9'].progress.geografi.questionSet);


// Legacy history session survives the refresh without losing stars, history or snapshot.
 const oldHist=await boot(path.join(appDir,'index.html')),ohr=oldHist.run;
 ohr("data.active='9';data.subject='historia';renderAll();showQuestion();progress().questionIndex=1;player().stars=9;player().total=12;player().correct=9");
 const histSnapshot=oldHist.state();
 const legacyHist={"question":"Vad är en primärkälla?","answer":"En källa från tiden eller händelsen som undersöks","options":["Alltid en modern lärobok","En påhittad berättelse","En källa utan innehåll","En källa från tiden eller händelsen som undersöks"],"correctIndex":3,"explanation":"Ett brev eller foto från tiden kan vara en primärkälla.","grade":3,"difficulty":null,"reviewStatus":"awaiting_teacher_review","source":"existing-app-bank","id":"historia-7-p3","lgr22Focus":"Historiska källor, tolkningar och historiebruk","lgr22ReviewStatus":"provisional_teacher_review_required"};
 histSnapshot.profiles['9'].progress.historia.questionSet.questions[1]=legacyHist;
 histSnapshot.profiles['9'].progress.historia.history.push({id:legacyHist.id,textKey:questionKey(legacyHist.question),ok:true,answer:legacyHist.answer,sourceTopic:'Tidslinjer och historiska källor'});
 const histReload=await boot(path.join(appDir,'index.html'),histSnapshot);
 assert.equal(histReload.run('currentQuestion.question'),legacyHist.question);
 assert.equal(histReload.run('currentQuestion.answer'),legacyHist.answer);
 assert.equal(histReload.run('progress().questionIndex'),1);
 assert.equal(histReload.run('player().stars'),9);
 assert.deepEqual(histReload.state().profiles['9'].progress.historia.history,histSnapshot.profiles['9'].progress.historia.history);
 assert.deepEqual(histReload.state().profiles['9'].progress.historia.questionSet,histSnapshot.profiles['9'].progress.historia.questionSet);

 // Legacy religion session survives a refresh, including the removed source question, stars and history.
 const oldRel=await boot(path.join(appDir,'index.html')),orr=oldRel.run;
 orr("data.active='9';data.subject='religion';renderAll();showQuestion();progress().questionIndex=1;player().stars=10;player().total=13;player().correct=10");
 const relSnapshot=oldRel.state();
 const legacyRel={"question":"Du ska förklara detta för en klasskamrat: En handling som upprepas på ett särskilt sätt i en tradition är en … Vilket begrepp menas?","answer":"ritual","options":["ekvation","kontinent","ritual","val"],"correctIndex":2,"explanation":"Rätt begrepp: ritual. En handling som upprepas på ett särskilt sätt i en tradition är en …","grade":3,"difficulty":1,"reviewStatus":"awaiting_teacher_review","source":"existing-app-bank","id":"religion-3-p2","lgr22Focus":"Religioner och religiösa uttryck","lgr22ReviewStatus":"provisional_teacher_review_required"};
 relSnapshot.profiles['9'].progress.religion.questionSet.questions[1]=legacyRel;
 relSnapshot.profiles['9'].progress.religion.history.push({id:legacyRel.id,textKey:questionKey(legacyRel.question),ok:true,answer:legacyRel.answer,sourceTopic:'Religioner och uttryck'});
 const relReload=await boot(path.join(appDir,'index.html'),relSnapshot);
 assert.equal(relReload.run('currentQuestion.question'),legacyRel.question);
 assert.equal(relReload.run('currentQuestion.answer'),legacyRel.answer);
 assert.equal(relReload.run('progress().questionIndex'),1);
 assert.equal(relReload.run('player().stars'),10);
 assert.deepEqual(relReload.state().profiles['9'].progress.religion.history,relSnapshot.profiles['9'].progress.religion.history);
 assert.deepEqual(relReload.state().profiles['9'].progress.religion.questionSet,relSnapshot.profiles['9'].progress.religion.questionSet);

 // Legacy civics session: the replaced question snapshot and personal learning results survive.
 const oldCiv=await boot(path.join(appDir,'index.html')),ocr=oldCiv.run;
 ocr("data.active='9';data.subject='samhallskunskap';renderAll();showQuestion();progress().questionIndex=1;player().stars=15;player().total=20;player().correct=15");
 const civSnapshot=oldCiv.state();
 const legacyCiv={"question":"Vilken uppgift har Sveriges riksdag?","answer":"Besluta om lagar och statens budget","options":["Besluta om lagar och statens budget","Leda varje skola direkt","Döma i alla brottmål","Bestämma vädret"],"correctIndex":0,"explanation":"Riksdagen stiftar lagar och beslutar om statsbudgeten.","grade":3,"difficulty":1,"reviewStatus":"awaiting_teacher_review","source":"new-authored-draft","id":"samhällskunskap-1-p2","lgr22Focus":"Beslutsfattande och politiska idéer","lgr22ReviewStatus":"provisional_teacher_review_required"};
 const civProgress=civSnapshot.profiles['9'].progress.samhallskunskap;
 civProgress.questionSet.questions[1]=legacyCiv;
 civProgress.history.push({id:legacyCiv.id,textKey:questionKey(legacyCiv.question),ok:true,answer:legacyCiv.answer,sourceTopic:'Demokrati – beslut och påverkan'});
 const civReload=await boot(path.join(appDir,'index.html'),civSnapshot);
 assert.equal(civReload.run('currentQuestion.question'),legacyCiv.question);
 assert.equal(civReload.run('currentQuestion.answer'),legacyCiv.answer);
 assert.equal(civReload.run('progress().questionIndex'),1);
 assert.equal(civReload.run('player().stars'),15);
 assert.equal(civReload.run('player().total'),20);
 assert.deepEqual(civReload.state().profiles['9'].progress.samhallskunskap.history,civProgress.history);
 assert.deepEqual(civReload.state().profiles['9'].progress.samhallskunskap.questionSet,civProgress.questionSet);

 // Legacy biology session: removed question snapshot, stars and history remain intact.
 const oldBio=await boot(path.join(appDir,'index.html')),obr=oldBio.run;
 obr("data.active='9';data.subject='biologi';renderAll();showQuestion();progress().questionIndex=1;player().stars=17;player().total=22;player().correct=17");
 const bioSnapshot=oldBio.state();
 const legacyBio={"question":"Vilken del av en växt tar oftast upp vatten från marken?","answer":"Rötterna","options":["Kronbladen","Rötterna","Blombladen","Frukten"],"correctIndex":1,"explanation":"Rötterna tar upp vatten och mineralämnen.","grade":3,"difficulty":2,"reviewStatus":"awaiting_teacher_review","source":"existing-app-bank","id":"biologi-1-p3","lgr22Focus":"Natur och miljö","lgr22ReviewStatus":"provisional_teacher_review_required"};
 const bioProgress=bioSnapshot.profiles['9'].progress.biologi;
 bioProgress.questionSet.questions[1]=legacyBio;
 bioProgress.history.push({id:legacyBio.id,textKey:questionKey(legacyBio.question),ok:true,answer:legacyBio.answer,sourceTopic:'Ekologi och livets processer'});
 const bioReload=await boot(path.join(appDir,'index.html'),bioSnapshot);
 assert.equal(bioReload.run('currentQuestion.question'),legacyBio.question);
 assert.equal(bioReload.run('currentQuestion.answer'),legacyBio.answer);
 assert.equal(bioReload.run('progress().questionIndex'),1);
 assert.equal(bioReload.run('player().stars'),17);
 assert.equal(bioReload.run('player().total'),22);
 assert.deepEqual(bioReload.state().profiles['9'].progress.biologi.history,bioProgress.history);
 assert.deepEqual(bioReload.state().profiles['9'].progress.biologi.questionSet,bioProgress.questionSet);

 // Legacy physics session: a replaced question snapshot, history and stars survive.
 const oldPhysics=await boot(path.join(appDir,'index.html')),opr=oldPhysics.run;
 opr("data.active='9';data.subject='fysik';renderAll();showQuestion();progress().questionIndex=1;player().stars=17;player().total=22;player().correct=17");
 const physicsSnapshot=oldPhysics.state();
 const legacyPhysics={"question":"Vilket begrepp passar beskrivningen: En påverkan som kan ändra rörelse eller form kallas en ….","answer":"kraft","options":["skugga","blandning","kraft","temperatur"],"correctIndex":2,"explanation":"Rätt begrepp: kraft. En påverkan som kan ändra rörelse eller form kallas en …","grade":3,"difficulty":1,"reviewStatus":"awaiting_teacher_review","source":"existing-app-bank","id":"fysik-2-p1","lgr22Focus":"Fysiken i naturen och samhället","lgr22ReviewStatus":"provisional_teacher_review_required"};
 const physicsProgress=physicsSnapshot.profiles['9'].progress.fysik;
 physicsProgress.questionSet.questions[1]=legacyPhysics;
 physicsProgress.history.push({id:legacyPhysics.id,textKey:questionKey(legacyPhysics.question),ok:true,answer:legacyPhysics.answer,sourceTopic:'Krafter, rörelse och energi'});
 const physicsReload=await boot(path.join(appDir,'index.html'),physicsSnapshot);
 assert.equal(physicsReload.run('currentQuestion.question'),legacyPhysics.question);
 assert.equal(physicsReload.run('currentQuestion.answer'),legacyPhysics.answer);
 assert.equal(physicsReload.run('progress().questionIndex'),1);
 assert.equal(physicsReload.run('player().stars'),17);
 assert.equal(physicsReload.run('player().total'),22);
 assert.deepEqual(physicsReload.state().profiles['9'].progress.fysik.history,physicsProgress.history);
 assert.deepEqual(physicsReload.state().profiles['9'].progress.fysik.questionSet,physicsProgress.questionSet);

 // Journey model and knowledge map: actual progress only, no storage mutation.
 const initial=JSON.stringify(t.state());
 r('renderProgressMap();renderKnowledgeMap()');
 assert.equal(JSON.stringify(t.state()),initial);
 assert.match(t.node('mapTrack').innerHTML,/Etapp 1 · nivå 1–5/);
 assert.match(t.node('mapTrack').innerHTML,/aria-current="step"/);
 assert.equal((t.node('mapTrack').innerHTML.match(/data-resume="level"/g)||[]).length,1);
 const mathLevels=r('available().length'); const lastStart=Math.floor((mathLevels-1)/5)*5+1; assert.match(t.node('mapTrack').innerHTML,new RegExp('Etapp '+Math.ceil(mathLevels/5)+' · nivå '+lastStart+'–'+mathLevels));
 assert.match(t.node('mapTrack').innerHTML,/id="trail-chapter-0"/);
 assert.match(t.node('mapTrack').innerHTML,/class="trail-path hidden" id="trail-chapter-5"/);
 t.click('[data-chapter]');assert.match(t.node('mapTrack').innerHTML,/class="trail-path hidden" id="trail-chapter-0"/);
 t.click('[data-chapter]');assert.match(t.node('mapTrack').innerHTML,/class="trail-path" id="trail-chapter-0"/);
 const prior=JSON.stringify(t.state());t.click('[data-resume]');assert.equal(JSON.stringify(t.state()),prior);assert.equal(t.node('blockPanel').scrolled.block,'start');
 assert.equal(r("trailModel(available(),{blockIndex:0,completed:[]}).chapters.at(-1).steps.at(-1).checkpoint"),true);
 assert.equal(r("trailModel(available(),{blockIndex:5,completed:[]}).chapters[0].finished"),true);
 assert.equal(r("trailModel(available(),{blockIndex:5,completed:[]}).chapters[1].active"),true);
 assert.equal(r("trailModel(available(),{blockIndex:available().length,completed:[]}).current"),-1);
 assert.equal(r("knowledgeModel('matte',3,[]).every(t=>t.state==='unseen')"),true);
 assert.equal(r("knowledgeModel('franska',3,[]).length"),0);
 const synthetic=JSON.parse(r(`JSON.stringify((()=>{const t=available()[0].title,u=available().find(b=>b.title!==t).title,history=[...Array.from({length:4},()=>({sourceTopic:t,ok:false})),...Array.from({length:5},()=>({sourceTopic:u,ok:true}))],m=knowledgeModel('matte',3,history);return {weak:m.find(x=>x.topic===t),stable:m.find(x=>x.topic===u)}})())`));
 assert.equal(synthetic.weak.state,'review');assert.equal(synthetic.weak.count,4);assert.equal(synthetic.weak.right,0);
 assert.equal(synthetic.stable.state,'stable');assert.equal(synthetic.stable.count,5);assert.equal(synthetic.stable.right,5);
 assert.equal(r("knowledgeModel('matte',3,[{sourceTopic:available()[0].title,ok:true}])[0].state"),'learning');
 assert.equal(r(`(()=>{const topic=available()[0].title,other=available().find(b=>b.title!==topic).title,h=[{sourceTopic:topic,ok:true},...Array.from({length:80},()=>({sourceTopic:other,ok:true}))];const x=knowledgeModel('matte',3,h).find(r=>r.topic===topic);return x.state==='unseen'&&x.older})()`),true);
 assert.equal(r("knowledgeModel('matte',3,Array.from({length:15},()=>({sourceTopic:available()[0].title,ok:true}))).find(x=>x.state==='stable').count"),8);
 // Locked languages are not mistaken for completed subjects on profile changes.
 r("data.subject='franska';renderAll();showQuestion()");assert.equal(t.node('mode').textContent,'LÅST');assert.equal(t.node('knowledgeTopics').innerHTML,'');assert.equal(t.node('mapTrack').innerHTML,'');
 r("data.subject='matte';renderAll();showQuestion()");
 // Language UI smoke tests with actual eligible profiles and saved progress.
 const langTest=await boot(path.join(appDir,'index.html')),lr=langTest.run;
 for(const [id,sid] of [['11','tyska'],['12','franska']]){
  lr("data.active='"+id+"';data.subject='"+sid+"';renderAll();showQuestion()");
  assert.equal(langTest.node('languageTools').classList.contains('hidden'),false);
  assert.match(langTest.node('languageMatch').innerHTML,/Para ihop glosor/);
  const before=JSON.stringify(langTest.state());
  langTest.node('startMatch').click();
  assert.match(langTest.node('languageMatch').innerHTML,/data-match-left/);
  assert.equal(JSON.stringify(langTest.state()),before);
  assert.match(langTest.node('languageStatus').textContent,/stöds inte/);
  langTest.answer();assert.equal(langTest.node('languageTools').classList.contains('hidden'),true);
  langTest.tick();
  lr("data.subject='matte';renderAll();showQuestion()");
  assert.equal(langTest.node('languageTools').classList.contains('hidden'),true);
 }
 lr("data.active='9';data.subject='matte';renderAll();showQuestion()");
 // Profile and subject scroll, order in HTML, guarded auto/manual advance.
 assert.match(require('fs').readFileSync(path.join(appDir,'index.html'),'utf8'),/id="profiles"[\s\S]*id="subjects"[\s\S]*id="blockPanel"[\s\S]*id="worldPanel"/);
 t.click('[data-profile]');assert.equal(t.node('subjects').scrolled.behavior,'smooth');
 t.click('[data-subject]');assert.equal(t.node('blockPanel').scrolled.behavior,'smooth');
 t.answer();assert.equal([...t.timers.values()][0].delay,3000);t.tick();assert.equal(idx(),1);assert.match(t.node('knowledgeTopics').innerHTML,/1 av 1 senaste svar rätt/);
 t.answer(false);assert.equal([...t.timers.values()][0].delay,6000);const stale=t.node('next').onclick;t.node('next').click();stale();t.tick();assert.equal(idx(),2);assert.equal(total(),2);
 t.answer();const previous=t.node('next').onclick;r("data.active='11';renderAll();showQuestion()");previous();t.tick();assert.equal(idx(),0);assert.equal(total(),0);assert.equal(active(),'11');assert.doesNotMatch(t.node('knowledgeTopics').innerHTML,/senaste svar rätt/);
 r("data.active='9';renderAll();showQuestion()");assert.equal(idx(),3);assert.equal(total(),3);
 // shared math: exact same question texts for fresh grade-3 and grade-5.
 r("data.active='9';data.subject='matte'");
 const c3=r('JSON.stringify(selectQuestionSetForProfile(available()[0],{history:[]}).map(q=>q.question))');
 r("data.active='11'");
 const c5=r('JSON.stringify(selectQuestionSetForProfile(available()[0],{history:[]}).map(q=>q.question))');
 assert.equal(c3,c5);
 assert.equal(r('bank.__candidatePools.matte.byGrade.get(3)===bank.__candidatePools.matte.byGrade.get(5)'),true);
 // Correct diagnostic UI + resume across reload + result threshold.
 r("data.active='9';data.subject='matte';progress().blockIndex=4;progress().questionIndex=5;progress().questionSet=null;renderAll();showQuestion()");t.answer();assert(hidden());t.tick();assert(!hidden());t.node('diagnostic').click();assert(hidden());t.answer();assert(hidden());t.tick();assert.equal(r('diagIndex'),1);t.answer(false);assert(hidden());
 const stored=t.state(),reloaded=await boot(path.join(appDir,'index.html'),stored);assert.equal(reloaded.run('diagIndex'),2);assert.equal(reloaded.run('diagCorrect'),1);assert.equal(reloaded.run('diagMode'),true);
 for(let i=2;i<5;i++){reloaded.answer();if(i<4)reloaded.tick()}
 assert.equal(reloaded.timers.size,0);reloaded.node('next').click();assert.equal(reloaded.run('progress().lastDiagnostic.passed'),true);assert.equal(reloaded.run('progress().lastDiagnostic.correct'),4);assert.equal(reloaded.run('progress().blockIndex'),5);
 reloaded.run('progress().blockIndex=9;progress().questionIndex=6;progress().questionSet=null;renderAll();showQuestion()');reloaded.node('diagnostic').click();for(let i=0;i<5;i++){reloaded.answer(i<3);if(i<4)reloaded.tick()}reloaded.node('next').click();assert.equal(reloaded.run('progress().lastDiagnostic.passed'),false);assert.equal(reloaded.run('progress().blockIndex'),9);assert.equal(reloaded.run('progress().questionIndex'),0);
 // Adaptive review + mastery using actual question pools; no role assigned to diagnosis.
 const adapt=r(`(()=>{data.active='9';data.subject='matte';const blocks=available(),b=blocks.find(b=>b.title.startsWith('Addition')),weak=blocks[0].title,pool=bank.__candidatePools.matte.byGrade.get(3),history=pool.filter(x=>x.block.title===weak).slice(0,4).map(x=>({textKey:questionTextKey(x.q.question),ok:false}));const q=selectQuestionSetForProfile(b,{history});return JSON.stringify({weak,review:q.slice(0,6).filter(x=>x.adaptiveRole==='review').map(x=>x.sourceTopic),diag:q.slice(6).filter(x=>x.adaptiveRole).length,unique:new Set(q.map(x=>questionTextKey(x.question))).size})})()`);
 const ar=JSON.parse(adapt);assert.equal(ar.review.length,2);assert(ar.review.every(x=>x===ar.weak));assert.equal(ar.diag,0);assert.equal(ar.unique,11);
 assert(r(`(()=>{const b=available()[0],pool=bank.__candidatePools.matte.byGrade.get(3),h=pool.filter(x=>x.block.title===b.title).slice(0,5).map(x=>({textKey:questionTextKey(x.q.question),ok:false}));const a=selectQuestionSetForProfile(b,{history:h});const b2=selectQuestionSetForProfile(b,{history:h.map(x=>({...x,ok:true}))});return JSON.stringify(a.slice(6))===JSON.stringify(b2.slice(6))})()`));
 // Validate chapter/final checkpoint layout and the knowledge topic model across every profile and subject.
 assert(r(`(()=>{for(const c of children){for(const [sid] of subjectInfo){data.active=c.id;data.subject=sid;const blocks=available(),m=trailModel(blocks,{blockIndex:0,completed:[]}),n=knowledgeModel(sid,c.grade,[]);if(m.count!==blocks.length||m.chapters.flatMap(x=>x.steps).length!==blocks.length||m.chapters.some(x=>x.steps.length>5||!x.steps.at(-1).checkpoint)||n.some(t=>t.state!=='unseen')||(!blocks.length&&n.length))return false;if(blocks.length&&m.chapters.flatMap(x=>x.steps).filter(x=>x.state==='current').length!==1)return false}}return true})()`));
 // Full walk through every available profile/subject level with two simulated learners: weak, strong.
 const report=JSON.parse(r(`JSON.stringify((()=>{
  let levels=0,questions=0,review=0,challenge=0,scenarios=0;const failures=[],roles={};
  for(const c of children){data.active=c.id;for(const [sid] of subjectInfo){data.subject=sid;if(!available().length)continue;for(const scenario of ['weak','strong']){
   scenarios++;const p={history:[]};let previous=[];
   for(const block of available()){try{
    const q=selectQuestionSetForProfile(block,p);if(q.length!==11||new Set(q.map(x=>questionTextKey(x.question))).size!==11)throw Error('not 11 distinct');if(q.some(x=>x.options[x.correctIndex]!==x.answer||new Set(x.options).size!==4))throw Error('invalid answer');if(q.some(x=>previous.includes(questionTextKey(x.question))))throw Error('recent repeat');
    if(q.slice(6).some(x=>x.adaptiveRole))throw Error('adaptive diagnosis');if(q.some(x=>x.grade!==c.grade))throw Error('wrong grade');
    if(q.slice(0,6).filter(x=>x.adaptiveRole==='review').length>2)throw Error('too much review');
    const source=bank.__candidatePools[sid].byGrade.get(c.grade);if(q.some(x=>!source.some(record=>questionTextKey(record.q.question)===questionTextKey(x.question))))throw Error('wrong question pool');
    review+=q.filter(x=>x.adaptiveRole==='review').length;challenge+=q.filter(x=>x.adaptiveRole==='challenge').length;
    levels++;questions+=q.length;for(const item of q){p.history.push({textKey:questionTextKey(item.question),answer:item.answer,sourceTopic:item.sourceTopic,ok:scenario==='strong'});}p.history=p.history.slice(-400);previous=p.history.slice(-10).map(x=>x.textKey);
   }catch(e){failures.push([c.grade,sid,scenario,block.id,e.message]);break}}
  }}}
  return {levels,questions,review,challenge,scenarios,failures};
 })())`));
 console.log('Regression:',ar,report);assert.equal(report.failures.length,0);assert(report.review>0);assert(report.challenge>0);
 console.log('PASS journey chapters and checkpoints, locked subjects, knowledge states and profile isolation, profile scroll, subject scroll, auto/manual advance, timer cancellation, separate histories, same math pool, diagnostics pass/fail/resume, adaptive review and challenge, full question pool walk');
})().catch(e=>{console.error(e);process.exit(1)});
