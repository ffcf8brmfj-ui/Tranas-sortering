const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const {createLabController,AUTH_PARENT,AUTH_TEST}=require('../test-lab.js');
const sample=require('../test-lab-sample.json');
const app=path.resolve(__dirname,'..');
const bank=JSON.parse(fs.readFileSync(path.join(app,'question-bank-teacher-review-v1.json'),'utf8'));
const rules=fs.readdirSync(path.join(app,'supabase/migrations')).filter(x=>x.includes('checkpoint_rules_236')).map(f=>fs.readFileSync(path.join(app,'supabase/migrations',f),'utf8')).join('\n');
assert.equal(sample.questions.length,5);assert.equal(new Set(sample.questions.map(q=>q.id)).size,5);
for(const q of sample.questions){
 assert(rules.includes("('2.36','fysik',6,'"+sample.checkpoint+"','"+q.id+"')"));
 const src=bank.subjects.fysik.blocks.filter(b=>b.grade===6).flatMap(b=>[...b.practiceQuestions,...b.diagnostic.questions]).find(a=>a.id===q.id);
 assert.deepEqual(q.options,src.options);assert.equal(q.answer,src.answer);
}
const parentId='11111111-1111-4111-8111-111111111111',childId='22222222-2222-4222-8222-222222222222',p='33333333-3333-4333-8333-333333333333',foreign='44444444-4444-4444-8444-444444444444',code='55555555-5555-4555-8555-555555555555',rewardId='66666666-6666-4666-8666-666666666666',reqId='77777777-7777-4777-8777-777777777777';
const ok=data=>({data,error:null}),err=(code,message)=>({data:null,error:{code,message}});
let parent=null,child=null,created=false,paired=false,profileId=p,amt=0,reward=null,req=null,claimed=false,calls=[],childSignouts=0,anonCalls=0,networkError=false;
function snap(role){return {role,test_mode:true,profiles:[{id:role==='child'?profileId:p,grade:6,available:amt}],rewards:reward?[reward]:[],requests:req?[req]:[]}}
function auth(which){return {getSession:async()=>ok({session:(which==='parent'?parent:child)?{}:null}),getUser:async()=>ok({user:which==='parent'?parent:child}),signOut:async()=>{assert.equal(which,'child');child=null;childSignouts++;return ok({})},signInAnonymously:async arg=>{assert.equal(which,'child');assert.equal(arg.options.data.aa_pairing_code,code);anonCalls++;child={id:childId,is_anonymous:true};return ok({user:child})}}}
const pc={auth:auth('parent'),rpc:async(name,a)=>{calls.push(['parent',name,a]);switch(name){
 case 'aa_test_create':created=true;return ok('test-family');
 case 'aa_test_snapshot':return created?ok(snap('parent')):err('42501','Family not found');
 case 'aa_test_new_pairing':assert.equal(a.p_profile,p);return ok({code});
 case 'aa_test_set_reward':reward={id:rewardId,title:a.p_title,price:a.p_price,active:true};return ok(rewardId);
 case 'aa_test_decide':assert.equal(a.p_request,reqId);req.status=a.p_approve?'approved':'rejected';if(!a.p_approve)amt+=3;return ok(req.status);
 case 'aa_test_reset':claimed=false;amt=0;reward=null;req=null;return ok(null);
 default:throw Error('Unexpected parent action '+name);
}}};
const cc={auth:auth('child'),rpc:async(name,a)=>{calls.push(['child',name,a]);switch(name){
 case 'aa_pair_device':assert.equal(a.p_code,code);paired=true;profileId=p;return ok(p);
 case 'aa_test_snapshot':if(networkError)throw Error('network');return paired?ok(snap('child')):err('42501','Device not paired');
 case 'aa_test_claim':assert.equal(a.p_revision,sample.revision);assert.equal(a.p_checkpoint,sample.checkpoint);assert.equal(a.p_answers.length,5);if(claimed)return ok({status:'already_credited',stars:0});let correct=a.p_answers.filter((x,i)=>x.id===sample.questions[i].id&&x.selected===sample.questions[i].answer).length;if(correct<4)return ok({status:'not_passed',stars:0});claimed=true;amt+=5;return ok({status:'credited',stars:5});
 case 'aa_test_request':assert.equal(a.p_reward,rewardId);req={id:reqId,status:'pending',title:reward.title,price:3};amt-=3;return ok(reqId);
 default:throw Error('Unexpected child action '+name);
}}};
(async()=>{let n=0;const check=(x,m)=>{assert(x,m);n++};
const c=createLabController(pc,cc,sample,()=>code);check(AUTH_PARENT!==AUTH_TEST,'distinct auth storage');
check((await c.inspect()).role==='signed-out','no parent');await assert.rejects(c.start(),/förälder/);n++;
parent={id:parentId,is_anonymous:false};check((await c.inspect()).role==='setup','no test family yet');
check((await c.start()).role==='ready','create and auto pair');check(anonCalls===1,'one test child');check(childSignouts===0,'no production signout');
check((await c.start()).role==='ready'&&anonCalls===1,'idempotent setup');
check((await c.claim(3)).result.status==='not_passed'&&amt===0,'fail no stars');
check((await c.claim(5)).result.status==='credited'&&amt===5,'credit test stars');
check((await c.claim(5)).result.status==='already_credited'&&amt===5,'idempotent credit');
check((await c.createReward()).child.rewards.length===1,'test reward');check((await c.createReward()).child.rewards.length===1,'no repeat reward');
await assert.rejects(c.request(foreign),/testkontot/);n++;
check((await c.request(rewardId)).parent.requests.length===1&&amt===2,'reserve test reward');
await assert.rejects(c.decide(foreign,true),/testkontot/);n++;
check((await c.decide(reqId,false)).parent.requests[0].status==='rejected'&&amt===5,'reject refund');
check((await c.request(rewardId)).parent.requests[0].status==='pending','request again');
check((await c.decide(reqId,true)).parent.requests[0].status==='approved'&&amt===2,'approve');
check((await c.reset()).child.profiles[0].available===0&&reward===null&&req===null,'only test reset');
profileId=foreign;check((await c.inspect()).role==='pair','different test profile blocked');
await assert.rejects(c.claim(5),/testkontot/);n++;
check((await c.start()).role==='ready'&&childSignouts===1&&anonCalls===2,'mismatched test session recycled');
networkError=true;await assert.rejects(c.start(),/network/);n++;check(anonCalls===2,'network error does not create orphan session');networkError=false;
check(calls.every(([,name])=>name.startsWith('aa_test_')||name==='aa_pair_device'),'no production wallet mutation calls');
console.log('PASS '+n+' test-lab controller checks; real catalog sample scope verified');
})().catch(e=>{console.error(e);process.exit(1)});
