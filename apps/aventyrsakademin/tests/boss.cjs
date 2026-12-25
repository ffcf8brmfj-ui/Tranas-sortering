const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const B=require('../boss-engine'),M=require('../millionaire-engine'),catalog=require('../millionaire-catalog-v1.json');
const counts={9:1443,11:1434,12:1283,adult:1628};let seed=513;const rng=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
const snapshot=s=>JSON.stringify(s),verify=s=>assert.deepEqual(B.read(snapshot(s),s.profile),s);
function play(s,pool,right=true,weak=true){
 const a=s.active;assert.equal(a.stage,'offer');const [,tier,vulnerable]=B.phase(a),i=a.offers.findIndex(q=>vulnerable.includes(q.subject)===weak),q=a.offers[i];assert(i>=0);assert.equal(q.tier,tier);assert.equal(q.grade,B.PROFILES[s.profile].grade);
 const alternatives=pool.filter(x=>x.tier===tier&&vulnerable.includes(x.subject)===weak&&!a.usedGroups.includes(x.subject+':'+x.group));if(alternatives.length)assert(!a.usedGroups.includes(q.subject+':'+q.group),'Unnecessary repeat');
 B.choose(s,i,a.turn);verify(s);const before=snapshot(s);assert.throws(()=>B.choose(s,i,a.turn));assert.equal(snapshot(s),before);
 const hp=a.hp,selected=right?q.answer:q.options.find(x=>x!==q.answer);B.answer(s,selected,a.turn);verify(s);assert.equal(a.hp,Math.max(0,hp-(right?B.damage(tier,weak):0)));assert.equal(a.feedback.right,right);const after=snapshot(s);assert.throws(()=>B.answer(s,selected,a.turn));assert.equal(snapshot(s),after);if(a.stage==='won')assert.throws(()=>B.advance(s,pool,a.turn,rng));return a;
}
for(const [profile,p] of Object.entries(B.PROFILES)){
 const pool=B.preparePool(M.buildPool(catalog,require(p.grade===20?'../adult-question-bank-v1.json':'../question-bank-teacher-review-v1.json'),p.grade),profile);
 assert.equal(pool.length,counts[profile]);assert.equal(pool.some(q=>q.subject==='tyska'),p.grade===5);assert.equal(pool.some(q=>q.subject==='franska'),p.grade===6);
 const distribution=[0,0,0,0];
 for(let sample=0;sample<160;sample++){const trial=B.empty(profile);B.start(trial,'moss',pool,rng);for(const q of trial.active.offers)distribution[q.options.indexOf(q.answer)]++}
 assert(distribution.every(n=>n>=45&&n<=115),JSON.stringify({profile,distribution}));console.log('PASS shuffled answer positions',profile,distribution);
 const s=B.empty(profile);assert.throws(()=>B.start(s,'star',pool,rng));
 for(const boss of B.BOSSES){B.start(s,boss.id,pool,rng);verify(s);let phases=new Set(),turns=0;while(s.active.stage!=='won'){const a=play(s,pool,true,turns%2===0);phases.add(a.phase);turns++;assert(turns<=15);if(a.stage!=='won'){const turn=a.turn;B.advance(s,pool,turn,rng);verify(s);assert.throws(()=>B.advance(s,pool,turn,rng))}}assert.equal(phases.size,3);assert.equal(s.trophies[boss.id].wins,1);assert(s.trophies[boss.id].master);B.leave(s)}
 assert.equal(Object.keys(s.trophies).length,4);assert(!s.active);verify(s);
 // Fresh state: fail the second phase five times, then recover without losing earlier phase.
 const r=B.empty(profile);B.start(r,'moss',pool,rng);while(r.active.phase===0){const a=play(r,pool);B.advance(r,pool,a.turn,rng)}
 assert.equal(r.active.phase,1);const original=r.active.usedIds.slice();for(let i=0;i<5;i++){const a=play(r,pool,false);assert.equal(a.hp,B.maxHp(a));B.advance(r,pool,a.turn,rng);verify(r)}
 assert.equal(r.active.retries,1);assert.equal(r.active.phase,1);assert.equal(r.active.step,0);assert.equal(r.active.wrong,5);assert.deepEqual(r.active.usedIds.slice(0,original.length),original);
 while(r.active.stage!=='won'){const a=play(r,pool);if(a.stage!=='won')B.advance(r,pool,a.turn,rng)}
 assert(!r.trophies.moss.master);assert.equal(r.trophies.moss.bestMistakes,5);assert.equal(r.trophies.moss.wins,1);B.leave(r);B.start(r,'moss',pool,rng);while(r.active.stage!=='won'){const a=play(r,pool);if(a.stage!=='won')B.advance(r,pool,a.turn,rng)}assert(r.trophies.moss.master);assert.equal(r.trophies.moss.wins,2);assert.equal(r.trophies.moss.bestMistakes,0);
 assert.throws(()=>B.read(snapshot(r),profile==='9'?'11':'9'));assert.throws(()=>B.read('{invalid',profile));const broken=JSON.parse(snapshot(r));broken.active.hp=-1;assert.throws(()=>B.validate(broken,profile));console.log('PASS profile',profile,counts[profile],'four bosses, retry, trophy, snapshots and duplicate actions');
}
const keys=Object.keys(B.PROFILES).map(B.key);assert.equal(new Set(keys).size,4);assert.throws(()=>B.key('constructor'));assert.throws(()=>B.key('unknown'));
const root=path.resolve(__dirname,'..'),read=f=>fs.readFileSync(path.join(root,f),'utf8'),sw=read('sw.js'),html=read('index.html');
for(const f of ['boss.html','boss.css?rev=2.59.1','boss.js?rev=2.59','boss-engine.js?rev=2.59','boss-atlas.webp','millionaire-engine.js?rev=2.59','millionaire-catalog-v1.json?rev=2.55','adult-question-bank-v1.json?rev=2.51','question-bank-teacher-review-v1.json?rev=2.46'])assert(sw.includes("'./"+f+"'"),f);
assert(sw.includes("url.pathname.endsWith('/boss.html')?caches.match('./boss.html')"));assert(html.includes('id="bossLink"'));assert(html.includes("boss.html?profile='+encodeURIComponent(data.active)"));assert(html.includes('boss.html?profile=adult'));assert(!/supabase|wallet|league-auth|reward-shop/i.test(read('boss.js')));console.log('PASS profile isolation, offline assets, navigation, no backend access');
