// Mobile layout contract and scroll behavior: no DOM/network/user state needed.
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict');
const app=path.resolve(__dirname,'..');
const read=f=>fs.readFileSync(path.join(app,f),'utf8');
const css=read('mobile.css'),html=read('index.html'),sw=read('sw.js');
for(const f of ['index.html','spargris-konto.html','spargris-test.html']){
 const s=read(f);
 assert(s.includes('viewport-fit=cover'),f+' has safe-area viewport');
 assert(s.indexOf('href="./mobile.css?rev=2.48"')>s.indexOf('</style>'),f+' loads overrides after inline style');
 assert(!s.includes('user-scalable=no')&&!s.includes('maximum-scale=1'),f+' keeps pinch zoom');
}
assert(sw.includes("'aventyrsakademin-v75'"));
assert(sw.includes("'./mobile.css?rev=2.48'"));
assert(sw.includes("'./question-bank-teacher-review-v1.json?rev=2.46'"));
assert(sw.includes("'./adult-question-bank-v1.json?rev=2.47.2'"));
for(const side of ['top','right','bottom','left'])assert(css.includes('safe-area-inset-'+side));
assert(css.includes('min-height: 56px'));
assert(css.includes('min-height: 44px'));
assert(css.includes('overflow-wrap: anywhere'));
assert(!/overflow-x\s*:\s*hidden/.test(css),'do not mask horizontal overflow globally');
const helper=html.slice(html.indexOf('function keepMobilePromptVisible('),html.indexOf('function scrollToQuestion('));
let mobile=true,viewport={height:600,offsetTop:0},panel={top:-300,bottom:400},prompt={top:-250},rendered=0,scrolled=0;
const sandbox={window:{visualViewport:viewport,innerHeight:600},matchMedia:()=>({matches:mobile}),$:id=>id==='panel'?{getBoundingClientRect:()=>panel}:{getBoundingClientRect:()=>prompt,scrollIntoView:o=>{assert.equal(o.behavior,'auto');assert.equal(o.block,'start');scrolled++}}};
vm.runInNewContext(helper,sandbox);
function run(expected){const old=rendered;scrolled=0;sandbox.keepMobilePromptVisible('panel','question',()=>rendered++);assert.equal(rendered,old+1);assert.equal(scrolled,expected);}
run(1); // long question, user answered below its top
prompt={top:100};run(0);
prompt={top:580};run(1);
panel={top:-900,bottom:-50};run(0); // user has scrolled past; don't pull them back
panel={top:800,bottom:1000};run(0); // user has scrolled above
panel={top:-300,bottom:400};mobile=false;run(0);
mobile=true;viewport.offsetTop=150;viewport.height=350;prompt={top:130};run(1);
assert(html.includes("keepMobilePromptVisible('blockPanel','question',()=>{if(isDiag)"));
assert(html.includes("keepMobilePromptVisible('repeatPanel','repeatQuestion',showRepeatQuestion)"));
console.log('Mobile: shared CSS, safe-area, cache, zoom and 7 mobile prompt-scroll scenarios passed');
