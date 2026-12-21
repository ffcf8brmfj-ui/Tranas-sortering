// Run with node apps/aventyrsakademin/tests/regression.cjs
// Tests use a simulated DOM and timers, not production users or browser storage.
const vm=require('node:vm'),fs=require('node:fs'),assert=require('node:assert/strict');
const path=require('node:path');
const appDir=path.resolve(__dirname,'..');
const bank=JSON.parse(fs.readFileSync(path.join(appDir,'question-bank-teacher-review-v1.json'),'utf8'));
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
 // Profile and subject scroll, order in HTML, guarded auto/manual advance.
 assert.match(require('fs').readFileSync(path.join(appDir,'index.html'),'utf8'),/id="profiles"[\s\S]*id="subjects"[\s\S]*id="blockPanel"[\s\S]*id="worldPanel"/);
 t.click('[data-profile]');assert.equal(t.node('subjects').scrolled.behavior,'smooth');
 t.click('[data-subject]');assert.equal(t.node('blockPanel').scrolled.behavior,'smooth');
 t.answer();assert.equal([...t.timers.values()][0].delay,3000);t.tick();assert.equal(idx(),1);
 t.answer(false);assert.equal([...t.timers.values()][0].delay,6000);const stale=t.node('next').onclick;t.node('next').click();stale();t.tick();assert.equal(idx(),2);assert.equal(total(),2);
 t.answer();const previous=t.node('next').onclick;r("data.active='11';renderAll();showQuestion()");previous();t.tick();assert.equal(idx(),0);assert.equal(total(),0);assert.equal(active(),'11');
 r("data.active='9';renderAll();showQuestion()");assert.equal(idx(),3);assert.equal(total(),3);
 // shared math: exact same question texts for fresh grade-3 and grade-5.
 r("data.active='9';data.subject='matte'");
 const c3=r('JSON.stringify(selectQuestionSetForProfile(available()[0],{history:[]}).map(q=>q.question))');
 r("data.active='11'");
 const c5=r('JSON.stringify(selectQuestionSetForProfile(available()[0],{history:[]}).map(q=>q.question))');
 assert.equal(c3,c5);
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
 console.log('PASS profile scroll, subject scroll, auto/manual advance, timer cancellation, separate histories, same math pool, diagnostics pass/fail/resume, adaptive review and challenge, full question pool walk');
})().catch(e=>{console.error(e);process.exit(1)});
