'use strict';
const assert=require('node:assert/strict'),W=require('../weekly-challenge'),L=require('../league');
const bank=require('../adult-question-bank-v1.json');
const qs=Object.entries(bank.subjects).map(([subject,s])=>({...s.blocks[0].practiceQuestions[0],subject,prompt:s.blocks[0].practiceQuestions[0].question}));
const member='player-a', other='player-b', week='2026-12-21', ends_at='2026-12-27T23:00:00Z';
const row=(id,answered,score,started=answered>0)=>({id,name:id,avatar:'🦊',answered,score,started});
let started=false,results=[],calls=[],online=true,lost=false,expired=false,stale=false;
const copy=v=>JSON.parse(JSON.stringify(v));
function snapshot(){
 const n=results.length,q=qs[n],l=qs[n-1];
 return {member,week:expired?'2026-12-28':week,ends_at:expired?'2027-01-03T23:00:00Z':ends_at,started,answered:n,score:results.filter(Boolean).length,question:started&&n<10?{id:q.id,subject:q.subject,prompt:q.prompt,options:q.options}:null,last:n?{id:l.id,correct:results[n-1],answer:l.answer,explanation:l.explanation,prompt:l.prompt,subject:l.subject}:null,expired,stale,board:[row(member,n,n===10?results.filter(Boolean).length:null,started),row(other,0,null,false)],previous_board:[]};
}
async function rpc(action,p){calls.push([action,copy(p)]);assert.equal(p.member,member);if(!online)throw Error('offline');stale=false;
 if(action==='start'){assert.equal(p.week,week);started=true;}
 if(action==='answer'){if(expired)return snapshot();assert.equal(p.week,week);assert.equal(p.question,qs[p.index].id);if(p.index<results.length)stale=true;else{assert.equal(p.index,results.length);results.push(p.selected===qs[p.index].answer)}
 if(lost){lost=false;throw Error('connection lost after commit')}}
 return copy(snapshot())
}
const tick=async()=>{for(let i=0;i<20;i++)await new Promise(r=>setImmediate(r))};
(async()=>{
 const views=[];let c=W.createController({rpc,member,onChange:v=>views.push(v)});
 assert(await c.refresh());assert.equal(c.view().state.started,false);assert.equal(c.answer(1),false);
 assert(await c.begin());assert(c.view().open);assert(c.view().state.started);
 let q=qs[0],i=q.options.indexOf(q.answer);const pending=c.answer(i);assert.equal(c.answer(i),false);assert(await pending);assert.equal(results.length,1);assert(c.view().feedback);assert.equal(c.answer(i),false);
 c.next();c.pause();assert(!c.view().open);assert(c.begin());assert(c.view().open);assert.equal(c.view().state.answered,1);
 q=qs[1];lost=true;assert.equal(await c.answer(q.options.indexOf(q.answer)),false);assert(c.view().blocked);assert.equal(results.length,2);assert.equal(c.answer(0),false);
 assert(await c.refresh());assert.equal(c.view().state.answered,2);assert(!c.view().blocked);assert.equal(c.view().state.score,2);
 // Another device answers while this one is open.
 results.push(false);assert(await c.answer(qs[2].options.indexOf(qs[2].answer)));assert.equal(c.view().state.answered,3);assert.equal(c.view().state.score,2);assert.match(c.view().error,/redan/);
 for(let j=3;j<10;j++){assert(await c.answer(qs[j].options.indexOf(qs[j].answer)));assert(c.view().feedback);c.next()}
 assert.equal(c.view().state.score,9);assert.equal(c.view().state.answered,10);assert(!c.view().open);assert.equal(c.answer(0),false);assert.equal(c.begin(),true);assert(!c.view().open);
 assert.deepEqual(W.ranked([row('a',10,7),row('b',10,9),row('c',10,9),row('d',3,null)]).map(r=>[r.id,r.rank]),[['b',1],['c',1],['a',3]]);
 assert(!W.validState({...snapshot(),member:other},member));assert(!W.validState({...snapshot(),score:11},member));
 assert(!W.validState({...snapshot(),board:[row('a',2,2)]},member));
 c.destroy();assert.equal(await c.refresh(),false);
 // New week rolls over without transferring an old response.
 started=true;results=[];c=W.createController({rpc,member});await c.refresh();c.begin();expired=true;started=false;
 assert(await c.answer(0));assert(!c.view().open);assert.equal(c.view().state.week,'2026-12-28');assert.equal(c.view().state.answered,0);
 expired=false;started=false;results=[];
 online=false;assert.equal(await c.refresh(),false);assert(c.view().blocked);online=true;
 await c.refresh();assert(!c.view().blocked);
 // Exercise real league activation with mocked SDK, actual weekly controls.
 const nodes=new Map();
 class El{constructor(){this.textContent='';this.innerHTML='';this.style={};this.disabled=false;this.classes=new Set();this.classList={add:k=>this.classes.add(k),remove:k=>this.classes.delete(k),toggle:(k,on)=>on?this.classes.add(k):this.classes.delete(k)}}}
 const doc={getElementById(id){if(!nodes.has(id))nodes.set(id,new El());return nodes.get(id)},querySelectorAll:()=>[],hidden:false};
 const win={addEventListener(){},setInterval(){},location:{reload(){}}};
 const snap={member:{id:member,name:'A',avatar:'🦊',owner:true},group:'Familj',revision:0,state:{},board:[{id:member,name:'A',avatar:'🦊',levels:0,stars:0,weekly:0}]};
 let called=[];const session={user:{id:'uid',is_anonymous:true}},sdk={createClient:()=>({auth:{getSession:async()=>({data:{session}}),getUser:async()=>({data:{user:session.user}})},rpc:async(name,p)=>{called.push(name);if(name==='aa_league')return{data:snap};if(name==='aa_achievements'){assert.equal(p.p_member,member);return{data:{member,levels:0,diagnoses:0,perfect:0,bestCheckpoint:null,subjects:0,completedSubjects:0,totalSubjects:10,weeklyCompleted:0,weeklyBest:null,weeklyImproved:0}}}assert.equal(name,'aa_weekly_challenge');return {data:await rpc(p.p_action,p.p_payload)}}})};
 const storageMap=new Map(),storage={getItem:k=>storageMap.get(k)||null,setItem:(k,v)=>{assert(k.startsWith(L.PREFIX));storageMap.set(k,v)}};
 global.AAWeeklyChallenge=W;global.AAAchievements=require('../achievements');
 let activate=0;L.mount({loadSdk:async()=>sdk,start:()=>activate++,storage,document:doc,window:win});await tick();assert.equal(activate,1);assert(called.includes('aa_weekly_challenge'));assert(called.includes('aa_achievements'));assert.equal(doc.getElementById('leagueAchievementCount').textContent,'0/9');
 assert.match(doc.getElementById('weeklySummary').textContent,/10 frågor/);
 doc.getElementById('weeklyStart').onclick();await tick();assert.match(doc.getElementById('weeklyQuestion').textContent,/./);assert.match(doc.getElementById('weeklyAnswers').innerHTML,/data-weekly-answer/);assert.doesNotMatch(doc.getElementById('weeklyAnswers').innerHTML,/class="answer"/);
 assert.equal(storageMap.size,1);delete global.AAWeeklyChallenge;delete global.AAAchievements;
 console.log('Weekly challenge: resume, ten subjects, network recovery, idempotency, multi-device, rollover, ties, validation and real league mount passed');
})().catch(e=>{console.error(e);process.exitCode=1});
