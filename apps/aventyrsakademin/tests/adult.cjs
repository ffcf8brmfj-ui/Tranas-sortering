'use strict';
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),path=require('node:path');
const appDir=path.resolve(__dirname,'..'),file=path.join(appDir,'index.html');
const bank=JSON.parse(fs.readFileSync(path.join(appDir,'adult-question-bank-v1.json'),'utf8'));
const ostberg=bank.subjects.allmanbildning.blocks[10].diagnostic.questions.find(q=>q.id==='adult-allmanbildning-11-q10-r472');
assert(ostberg);assert.deepEqual([...ostberg.options].sort(),['Carl Westman','Gunnar Asplund','Ivar Tengbom','Ragnar Östberg'].sort());
const CHILD_SENTINEL=JSON.stringify({active:'11',profiles:{'11':{stars:918}}}),AUTH_SENTINEL='no adult auth access',SYNC_SENTINEL='no adult wallet access';
const questionKey=s=>s.normalize('NFKC').toLowerCase().replace(/[^\p{L}\p{N}]+/gu,' ').trim();
const ids=new Set(),texts=new Set();
const newIds=new Set();
let count=0,levels=0;
assert.equal(Object.keys(bank.subjects).length,10);
for(const [sid,subject] of Object.entries(bank.subjects)){
 let last=0;
 for(const b of subject.blocks){levels++;assert.equal(b.grade,20);assert(b.id.startsWith('adult-'+sid+'-'));assert.equal(b.practiceQuestions.length,6);assert.equal(b.diagnostic.questions.length,5);
  for(const q of [...b.practiceQuestions,...b.diagnostic.questions,...(b.practiceAlternatives||[])]){assert(!ids.has(q.id));ids.add(q.id);assert(!texts.has(questionKey(q.question)),q.question);texts.add(questionKey(q.question));assert.equal(q.grade,20);assert.equal(q.options.length,4);assert.equal(new Set(q.options).size,4);assert.equal(q.options[q.correctIndex],q.answer);assert(q.explanation.length>=15);assert(q.difficulty>=last);if(q.bankRevision){assert(['2.47','2.47.2','2.49','2.50','2.51'].includes(q.bankRevision));assert(q.variantOf);newIds.add(q.id)}count++;}
  last=b.practiceQuestions[0].difficulty;
 }
}
const expandedSubjects=['geografi','historia','fysik','kemi','biologi','samhallskunskap'];
for(const sid of expandedSubjects){
 for(const b of bank.subjects[sid].blocks){
  const variants=b.practiceAlternatives;
  assert.equal(variants.length,6);
  assert.equal(new Set(variants.map(q=>q.variantOf)).size,6);
  assert.equal(variants.filter(q=>q.bankRevision==='2.50').length,4);
  for(const q of variants)assert(b.practiceQuestions.some(base=>(base.variantOf||base.id)===q.variantOf));
 }
}
assert.equal(count,1388);assert.equal(levels,100);assert.equal(newIds.size,678);
// A generated active bank and its production migration agree on every new row.
const SQL=fs.readFileSync(path.join(appDir,'supabase/migrations/20261222192336_aventyrsakademin_adult_review_247.sql'),'utf8');
const DISTRACT_SQL=fs.readFileSync(path.join(appDir,'supabase/migrations',fs.readdirSync(path.join(appDir,'supabase/migrations')).find(p=>p.endsWith('_aventyrsakademin_adult_distractors_2472.sql'))),'utf8')+fs.readFileSync(path.join(appDir,'supabase/migrations','20261223064741_aventyrsakademin_adult_distractor_clarification_2472.sql'),'utf8');
const REVIEW_SQL=fs.readFileSync(path.join(appDir,'supabase/migrations',fs.readdirSync(path.join(appDir,'supabase/migrations')).find(p=>p.endsWith('_aventyrsakademin_adult_review_249.sql'))),'utf8');
const EXPANSION_SQL=fs.readFileSync(path.join(appDir,'supabase/migrations',fs.readdirSync(path.join(appDir,'supabase/migrations')).find(p=>p.endsWith('_aventyrsakademin_adult_expansion_250.sql'))),'utf8');
const REVIEW251_SQL=fs.readFileSync(path.join(appDir,'supabase/migrations',fs.readdirSync(path.join(appDir,'supabase/migrations')).find(p=>p.endsWith('_aventyrsakademin_adult_review_251.sql'))),'utf8');
const lit=s=>"'"+s.replace(/'/g,"''")+"'",arr=xs=>'array['+xs.map(lit).join(',')+']::text[]';
for(const [sid,subject] of Object.entries(bank.subjects)){
 const counts=[0,0,0,0],distractCounts=[0,0,0,0],reviewCounts=[0,0,0,0],expansionCounts=[0,0,0,0],review251Counts=[0,0,0,0];
 for(const b of subject.blocks)for(const q of [...b.practiceQuestions,...b.diagnostic.questions,...(b.practiceAlternatives||[])]){
  if(!q.bankRevision)continue;
  const sql=q.bankRevision==='2.51'?REVIEW251_SQL:q.bankRevision==='2.50'?EXPANSION_SQL:q.bankRevision==='2.49'?REVIEW_SQL:q.bankRevision==='2.47.2'?DISTRACT_SQL:SQL;
  (q.bankRevision==='2.51'?review251Counts:q.bankRevision==='2.50'?expansionCounts:q.bankRevision==='2.49'?reviewCounts:q.bankRevision==='2.47.2'?distractCounts:counts)[q.correctIndex]++;
  const mode=(/-a(?:47|50)$/.test(q.id))?'variant':'replacement';
  assert(sql.includes('('+[lit(q.id),lit(b.id),lit(q.answer),arr(q.options),lit(q.variantOf),lit(mode)].join(',')+')'),q.id+' league migration');
  assert(sql.includes('('+[lit(q.id),lit(sid),lit(q.question),arr(q.options),lit(q.answer),lit(q.explanation)].join(',')+')'),q.id+' weekly migration');
 }
 assert(Math.max(...counts)-Math.min(...counts)<=1,sid+' correct answer position balance');
 assert(Math.max(...distractCounts)-Math.min(...distractCounts)<=1,sid+' distractor revision answer position balance');
 assert(Math.max(...reviewCounts)-Math.min(...reviewCounts)<=1,sid+' 2.49 answer position balance');
 assert(Math.max(...review251Counts)-Math.min(...review251Counts)<=1,sid+' 2.51 answer position balance');
 assert(Math.max(...expansionCounts)-Math.min(...expansionCounts)<=1,sid+' 2.50 answer position balance');
}

async function boot(file,stored=null,league=false){
 const nodes=new Map(),storage=new Map([['aventyrsakademin-block-v1',CHILD_SENTINEL],['aventyrsakademin-wallet-auth-v1',AUTH_SENTINEL],['aventyrsakademin-wallet-sync-v1',SYNC_SENTINEL],...(stored?[['aventyrsakademin-adult-v1',JSON.stringify(stored)]]:[])]),timers=new Map();let sequence=0;
 class Node {
  constructor(id){this.id=id;this.className='';this.textContent='';this.style={};this.value='';this.disabled=false;this.children=[];this.classList={contains:c=>this.className.split(/\s+/).includes(c),toggle:(c,force)=>{const on=force??!this.classList.contains(c);this.classList[on?'add':'remove'](c);return on},add:c=>{if(!this.classList.contains(c))this.className+=' '+c},remove:c=>{this.className=this.className.split(/\s+/).filter(x=>x!==c).join(' ')}}}
  set innerHTML(html){this.html=html;this.children=[...html.matchAll(/<button\b([^>]*)>/g)].map(([,attrs])=>{let n=new Node('button');n.className=attrs.match(/class="([^"]*)"/)?.[1]||'';n.dataset={};for(const [,k,v] of attrs.matchAll(/data-([\w-]+)="([^"]*)"/g))n.dataset[k]=v;n.disabled=/\bdisabled\b/.test(attrs);return n})}
  get innerHTML(){return this.html||''}
  scrollIntoView(opts){this.scrolled=opts}
  click(){if(!this.disabled)this.onclick?.()}
 }
 const document={getElementById(id){if(!nodes.has(id))nodes.set(id,new Node(id));return nodes.get(id)},querySelectorAll(sel){const all=[...nodes.values()].flatMap(n=>n.children);if(sel==='.answer')return all.filter(n=>n.classList.contains('answer'));const k=sel.match(/\[data-([\w-]+)\]/)?.[1];return all.filter(n=>k in n.dataset&&(!sel.includes(':not(:disabled)')||!n.disabled))}};
 const context=vm.createContext({AAAchievements:require('../achievements.js'),AARepetition:require('../repetition.js'),location:{search:league?'?mode=adult&league=1':'?mode=adult'},AALeague:league?{...require('../league.js'),mount:({start})=>start(stored||require('../league.js').initial(),{name:'Ligatest',avatar:'🦁'},{stage(){},isConflict:()=>false})}:undefined,document,localStorage:{getItem:k=>{assert(!league,'League read solo storage');assert.equal(k,"aventyrsakademin-adult-v1");return storage.get(k)||null},setItem:(k,v)=>{assert(!league,'League wrote solo storage');assert.equal(k,"aventyrsakademin-adult-v1");storage.set(k,v)}},fetch:async url=>{assert.equal(url,'./adult-question-bank-v1.json?rev=2.51');return {ok:true,json:async()=>JSON.parse(JSON.stringify(bank))}},navigator:{},window:{addEventListener(){}},confirm:()=>true,console,setTimeout:(fn,delay)=>{timers.set(++sequence,{fn,delay});return sequence},clearTimeout:id=>timers.delete(id)});
 const js=fs.readFileSync(file,'utf8').match(/<script>([\s\S]*)<\/script>/)[1];
 vm.runInContext(js.replace(/\ninit\(\);/,'\nthis.ready=init();').replace('void init();','this.ready=init();'),context);await context.ready;
 const run=code=>vm.runInContext(code,context);
 assert.equal(run("!!currentQuestion"),true,document.getElementById('feedback').textContent);
 return {run,nodes,storage,timers,click:(selector)=>document.querySelectorAll(selector)[0]?.click(),answer:(ok=true)=>run('gradeAnswer('+(ok?'currentQuestion.correctIndex':'(currentQuestion.correctIndex+1)%4')+',diagMode)'),node:id=>document.getElementById(id),tick:()=>{const pending=[...timers.values()];timers.clear();for(const t of pending)t.fn()},state:()=>JSON.parse(run('JSON.stringify(data)'))};
}
(async()=>{
 const t=await boot(file),r=t.run;
 const isolated=()=>{assert.equal(t.storage.get('aventyrsakademin-block-v1'),CHILD_SENTINEL);assert.equal(t.storage.get('aventyrsakademin-wallet-auth-v1'),AUTH_SENTINEL);assert.equal(t.storage.get('aventyrsakademin-wallet-sync-v1'),SYNC_SENTINEL)};
 assert.equal(r("adultMode"),true);assert.equal(r("data.active"),'adult');assert.equal(r("wallet"),null);assert(t.node('walletPanel').classList.contains('hidden'));assert.equal(r("subjectInfo.length"),10);assert.equal(r("children.length"),1);assert.equal(r("available().length"),14);
 // Real practice, checkpoint and grade paths in the same engine as the children.
 let passed=0,rejected=0,questions=0;
 for(const sid of Object.keys(bank.subjects)){
  r("data.subject="+JSON.stringify(sid)+";renderAll();showQuestion()");
  const len=bank.subjects[sid].blocks.length;
  for(let i=0;i<len;i++){
   assert.equal(r("progress().blockIndex"),i);
   const set=JSON.parse(r("JSON.stringify(progress().questionSet.questions)"));
   assert.equal(set.length,11);assert.equal(new Set(set.map(q=>q.sourceQuestionId)).size,11);
   const allowed=bank.subjects[sid].blocks.slice(0,i+1).flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions,...(b.practiceAlternatives||[])]).map(q=>q.id);
   assert(set.every(q=>allowed.includes(q.sourceQuestionId)),sid+" future question at "+i);
   for(let j=0;j<6;j++){t.answer(true);t.tick();questions++}
   if(r("isDiagnosticMilestone(progress().blockIndex)")){
    t.node('diagnostic').click();assert.equal(r("diagMode"),true);
    if(rejected===0){
     for(let j=0;j<5;j++){t.answer(j<3);if(j<4)t.tick();else t.node('next').click();questions++}
     assert.equal(r("progress().lastDiagnostic.passed"),false);assert.equal(r("progress().blockIndex"),i);rejected++;
     t.node('next').click();
     for(let j=0;j<6;j++){t.answer(true);t.tick();questions++}
     t.node('diagnostic').click();
    }
    for(let j=0;j<5;j++){t.answer(j!==0);if(j<4)t.tick();else t.node('next').click();questions++}
    assert.equal(r("progress().lastDiagnostic.passed"),true);assert.equal(r("progress().lastDiagnostic.correct"),4);passed++;
    t.node('next').click();
   }else t.node('next').click();
  }
  assert.equal(r("progress().blockIndex"),len);isolated();
 }
 assert.equal(r("player().stars"),r("player().correct"));assert.equal(t.node('worldCompletion').textContent,'100/100 nivåer');assert(passed>=20);assert.equal(rejected,1);assert.equal(r('AAAchievements.localStats(player(),bank,20).diagnoses'),24);assert.equal(r('AAAchievements.localStats(player(),bank,20).completedSubjects'),10);assert.equal(r('AAAchievements.localStats(player(),bank,20).improved'),1);assert.match(t.node('achievementContent').innerHTML,/Akademimästaren/);
 const mid=await boot(file);mid.answer(true);mid.tick();const snapshot=mid.state(),reloaded=await boot(file,snapshot);assert.equal(reloaded.run('player().stars'),1);assert.equal(reloaded.run('progress().questionIndex'),1);assert.equal(reloaded.run('wallet'),null);assert.equal(reloaded.storage.get('aventyrsakademin-block-v1'),CHILD_SENTINEL);reloaded.node('reset').click();assert.equal(reloaded.run('player().stars'),0);assert.equal(reloaded.storage.get('aventyrsakademin-block-v1'),CHILD_SENTINEL);
 const diag=await boot(file);diag.run('progress().blockIndex=4;progress().questionIndex=6;progress().questionSet=null;renderAll();showQuestion();startDiagnostic()');diag.answer(true);diag.tick();const diagSave=diag.state(),diagReload=await boot(file,diagSave);assert.equal(diagReload.run('diagMode'),true);assert.equal(diagReload.run('diagIndex'),1);assert.equal(diagReload.run('diagCorrect'),1);
 // Old saved 2.40 snapshots keep their exact IDs and answer strings after revision 2.47.
 const prior=await boot(file);prior.run("data.subject='geografi';renderAll();showQuestion()");
 prior.run("progress().questionSet.questions[0]={...bank.subjects.geografi.blocks[0].practiceQuestions[0],id:'adult-geografi-01-q01',sourceQuestionId:'adult-geografi-01-q01',options:['Sydafrika','Andorra','Etiopien','Portugal'],correctIndex:1};showQuestion()");
 prior.answer(true);prior.tick();const oldSnapshot=prior.state();
 const oldResume=await boot(file,oldSnapshot);
 assert.deepEqual(oldResume.state().profiles.adult.progress.geografi.questionSet,oldSnapshot.profiles.adult.progress.geografi.questionSet);
 assert.equal(oldResume.run('progress().questionIndex'),1);
 // 2.49 changed both the meaning and answer of truth-value questions.
 // A saved pre-review question must still use its historical answer and options.
 const legacyLogic=await boot(file);
 legacyLogic.run("data.subject='logik';progress().blockIndex=9;progress().questionSet=null;renderAll();showQuestion()");
 legacyLogic.run("progress().questionSet.questions[0]={...progress().questionSet.questions[0],id:'adult-logik-10-q01',sourceQuestionId:'adult-logik-10-q01',question:'A är falskt, B är sant. Vad gäller för uttrycket A och B?',options:['Kan inte avgöras','A och B saknar sanningsvärden','Sant','Falskt'],answer:'Falskt',correctIndex:3,explanation:'Uttrycket blir falskt.'};showQuestion()");
 const savedLogic=legacyLogic.state(),resumedLogic=await boot(file,savedLogic);
 assert.deepEqual(resumedLogic.state().profiles.adult.progress.logik.questionSet,savedLogic.profiles.adult.progress.logik.questionSet);
 assert.equal(resumedLogic.run("currentQuestion.sourceQuestionId"),'adult-logik-10-q01');
 assert.equal(resumedLogic.run("currentQuestion.options[currentQuestion.correctIndex]"),'Falskt');
 resumedLogic.answer(true);resumedLogic.tick();assert.equal(resumedLogic.run('progress().questionIndex'),1);
 // Fresh variant, then original when the variation was already seen.
 const variant=await boot(file);
 variant.run("data.subject='geografi';renderAll();showQuestion()");
 assert.match(variant.run('currentQuestion.sourceQuestionId'),/-a47$/);
 variant.run("progress().history.push({textKey:questionTextKey(currentQuestion.question),ok:true});progress().questionSet=null;showQuestion()");
 assert.equal(variant.run('currentQuestion.sourceQuestionId'),'adult-geografi-01-q01-r472');
 const fresh250=await boot(file);
 fresh250.run("data.subject='fysik';renderAll();showQuestion()");
 const freshIds=JSON.parse(fresh250.run("JSON.stringify(progress().questionSet.questions.slice(0,6).map(q=>q.sourceQuestionId))"));
 assert.equal(freshIds.filter(q=>q.endsWith('-a50')).length,4);
 assert.equal(freshIds.filter(q=>q.endsWith('-a47')).length,2);
 const saved250=fresh250.state();
 const reload250=await boot(file,saved250);
 assert.deepEqual(reload250.state().profiles.adult.progress.fysik.questionSet,saved250.profiles.adult.progress.fysik.questionSet);
 fresh250.run("progress().questionSet.questions.slice(0,6).forEach(q=>progress().history.push({textKey:questionTextKey(q.question),ok:true}));progress().questionSet=null;showQuestion()");
 const nextIds=JSON.parse(fresh250.run("JSON.stringify(progress().questionSet.questions.slice(0,6).map(q=>q.sourceQuestionId))"));
 assert(nextIds.every(q=>!freshIds.includes(q)));

 const l=await boot(file,null,true);assert(l.run('leagueMode'));assert.equal(l.run('child().name'),'Ligatest');
 let receipts=0,variantReceipts=0,expansionReceipts=0;
 for(const sid of Object.keys(bank.subjects)){
 l.run('data.subject='+JSON.stringify(sid)+';renderAll();showQuestion()');
 const bs=bank.subjects[sid].blocks;
 for(let j=0;j<bs.length;j++){
  const b=bs[j];for(let i=0;i<6;i++){l.answer(i!==0);l.tick()}
  const check=(j+1)%5===0||j===bs.length-1;
  if(check){l.node('diagnostic').click();for(let i=0;i<5;i++){l.answer(i!==0);if(i<4)l.tick();else l.node('next').click()}l.node('next').click()}else l.node('next').click();
  const r=l.state().leagueReceipts.at(-1);assert.equal(r.level,b.id);assert.equal(r.answers.length,check?11:6);assert.equal(new Set(r.answers.map(x=>x.id)).size,r.answers.length);
  for(let i=0;i<6;i++){const source=r.answers[i].id;assert(source===b.practiceQuestions[i].id||(b.practiceAlternatives||[]).some(q=>q.id===source&&q.variantOf===(b.practiceQuestions[i].variantOf||b.practiceQuestions[i].id))||([2,4].includes(i)&&bs.slice(0,j).some(z=>[...z.practiceQuestions,...z.diagnostic.questions,...(z.practiceAlternatives||[])].some(q=>q.id===source))))}
  if(check){const stage=bs.slice(Math.floor(j/5)*5,j+1);for(let i=0;i<5;i++)assert.equal(r.answers[i+6].id,stage[i%stage.length].diagnostic.questions[Math.floor(i/stage.length)].id)}
  if(r.answers.some(a=>a.id.endsWith('-a47')))variantReceipts++;if(r.answers.some(a=>a.id.endsWith('-a50')))expansionReceipts++;receipts++;
 }
 }
 assert.equal(receipts,100);assert.equal(variantReceipts,48);assert.equal(expansionReceipts,48);assert.equal(l.state().leagueReceipts.length,100);assert.equal(l.storage.get('aventyrsakademin-block-v1'),CHILD_SENTINEL);
 // Timed repetition resumes a saved diagnostic without consuming a checkpoint, XP, or league stars.
 const repeat=await boot(file);repeat.answer(false);repeat.tick();repeat.answer(true);repeat.tick();
 assert.equal(repeat.run('Object.keys(player().repetition.entries).length'),2);
 assert.equal(repeat.node('repeatStart').disabled,true);
 repeat.run('for(const e of Object.values(player().repetition.entries))e.d=Date.now()-1;renderRepeatDashboard()');
 repeat.run('progress().blockIndex=4;progress().questionIndex=6;progress().questionSet=null;renderAll();showQuestion();startDiagnostic()');repeat.answer(true);repeat.tick();
 const ordinaryBefore=repeat.state().profiles.adult;repeat.node('repeatStart').click();assert.equal(repeat.run('repeatOwner'),'adult');assert(repeat.node('learningContent').classList.contains('hidden'));assert.equal(repeat.run('currentQuestion'),null);
 repeat.run('gradeRepeat(repeatCurrent.q.correctIndex)');repeat.run('gradeRepeat(repeatCurrent.q.correctIndex)');assert.equal(repeat.run('player().repetition.session.answered'),1);assert.equal(repeat.run('player().stars'),ordinaryBefore.stars);
 const savedRepeat=repeat.state(),again=await boot(file,savedRepeat);assert.match(again.node('repeatStart').textContent,/Fortsätt repetition/);assert.equal(again.run('diagIndex'),1);again.node('repeatStart').click();again.run('gradeRepeat((repeatCurrent.q.correctIndex+1)%4)');assert.equal(again.run('player().repetition.last.answered'),2);assert.equal(again.run('player().repetition.last.correct'),1);again.node('repeatNext').click();again.node('repeatPause').click();assert.equal(again.run('diagMode'),true);assert.equal(again.run('diagIndex'),1);
 const afterRepeat=again.state().profiles.adult;for(const k of ['stars','total','correct','subjects'])assert.deepEqual(afterRepeat[k],ordinaryBefore[k]);for(const k of ['blockIndex','questionIndex','completed','questionSet','diagnosticSession','history'])assert.deepEqual(afterRepeat.progress.matte[k],ordinaryBefore.progress.matte[k]);assert.equal(afterRepeat.progress.matte.reviewHistory.length,2);assert.equal(afterRepeat.achievements.days.length,1);
 // The entire adult catalog can be tracked without changing any saved league receipt or exceeding the API snapshot limit.
 const leagueBefore=l.state();l.run('for(const e of Object.values(player().repetition.entries))e.d=Date.now()-1;renderRepeatDashboard()');l.node('repeatStart').click();for(let i=0;i<8;i++){assert(l.run('!!repeatCurrent'));l.run('gradeRepeat(repeatCurrent.q.correctIndex)');l.node('repeatNext').click()}l.node('repeatPause').click();
 const leagueAfter=l.state();assert.deepEqual(leagueAfter.leagueReceipts,leagueBefore.leagueReceipts);assert.equal(leagueAfter.profiles.adult.stars,leagueBefore.profiles.adult.stars);assert.equal(leagueAfter.profiles.adult.repetition.last.answered,8);assert.equal(leagueAfter.profiles.adult.achievements,undefined);assert(Buffer.byteLength(JSON.stringify(leagueAfter))<1400000);assert.equal(l.storage.get('aventyrsakademin-block-v1'),CHILD_SENTINEL);
 console.log({count,levels,passed,rejected,questions,leagueReceipts:receipts,repeatSessions:2,leagueSnapshotBytes:Buffer.byteLength(JSON.stringify(leagueAfter))});
})().catch(e=>{console.error(e);process.exitCode=1});
