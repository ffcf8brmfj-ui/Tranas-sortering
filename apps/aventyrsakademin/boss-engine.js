/* Bosskampen: isolated local game state; no wallet or league access. */
(function(root){'use strict';
const PROFILES={9:{grade:3,name:'🦊 Äventyraren'},11:{grade:5,name:'🐉 Upptäckaren'},12:{grade:6,name:'🦉 Forskaren'},adult:{grade:20,name:'👑 Mästaren'}};
const KEY='aventyrsakademin-boss-v1:';
const BOSSES=[
 {id:'moss',name:'Mossväktaren',icon:'🌿',phases:[['Vaken skog',1,['biologi','geografi']],['Rotpansar',1,['biologi','kemi']],['Skogens hjärta',2,['biologi','historia']]]},
 {id:'crystal',name:'Kristallgripen',icon:'💎',phases:[['Kristallvingar',1,['matte','geografi']],['Prismasköld',2,['fysik','kemi']],['Ljusets kärna',3,['matte','fysik']]]},
 {id:'storm',name:'Stormdraken',icon:'⛈️',phases:[['Åskmoln',2,['fysik','geografi']],['Vindvirvel',3,['matte','fysik']],['Blixtporten',4,['fysik','kemi']]]},
 {id:'star',name:'Stjärnväktaren',icon:'🌌',phases:[['Stjärnkarta',3,['geografi','engelska']],['Tidens ring',4,['historia','samhallskunskap']],['Kosmisk gåta',5,['matte','fysik','logik']]]}
];
const own=(o,k)=>Object.prototype.hasOwnProperty.call(o,k),obj=o=>o&&typeof o==='object'&&!Array.isArray(o);
const num=(v,min=0)=>Number.isSafeInteger(v)&&v>=min;
const check=(condition,message='Ogiltigt sparläge.')=>{if(!condition)throw Error(message)};
const getBoss=id=>BOSSES.find(b=>b.id===id);
const damage=(tier,weak=false)=>10+5*tier+(weak?5:0);
const phase=(a)=>getBoss(a.boss).phases[a.phase];
const maxHp=(a)=>4*damage(phase(a)[1]);
const group=q=>q.subject+':'+q.group;
const key=profile=>{check(own(PROFILES,profile),'Okänd profil.');return KEY+profile};
const empty=profile=>{key(profile);return {version:1,profile:String(profile),seq:0,trophies:{},seen:{},active:null}};
const unlocked=(s,id)=>{const i=BOSSES.findIndex(b=>b.id===id);return i>=0&&(i===0||!!s.trophies[BOSSES[i-1].id]?.wins)};
function shuffle(xs,rng){const a=[...xs];for(let i=a.length-1;i>0;i--){const j=Math.floor(rng()*(i+1));[a[i],a[j]]=[a[j],a[i]]}return a}
function validQ(q,grade,tier){return obj(q)&&q.grade===grade&&q.tier===tier&&['id','subject','question','explanation'].every(k=>typeof q[k]==='string'&&q[k].trim())&&(typeof q.group==='string'||num(q.group))&&Array.isArray(q.options)&&q.options.length===4&&q.options.every(x=>typeof x==='string'&&x.trim())&&new Set(q.options).size===4&&q.options.includes(q.answer)}
function preparePool(pool,profile){const grade=PROFILES[profile]?.grade;check(grade,'Okänd profil.');const out=pool.map(q=>({...q,grade})).filter(q=>num(q.tier,1)&&q.tier<=5&&validQ(q,grade,q.tier));check(out.length===pool.length&&new Set(out.map(q=>q.id)).size===out.length,'Frågebanken är inte giltig.');return out}
function offers(s,pool,rng){
 const a=s.active,[,tier,weak]=phase(a),grade=PROFILES[s.profile].grade;
 const eligible=pool.filter(q=>q.grade===grade&&q.tier===tier);
 // Aggregate legacy group counts through reviewed aliases without changing saved keys.
 const canonical=q=>q.conceptGroup||group(q),rawToCanonical=new Map(pool.map(q=>[group(q),canonical(q)])),counts=new Map();
 for(const [raw,n] of Object.entries(s.seen)){const c=rawToCanonical.get(raw)||raw;counts.set(c,(counts.get(c)||0)+n)}
 const used=new Set(a.usedGroups.map(raw=>rawToCanonical.get(raw)||raw));
 const pick=(xs)=>{check(xs.length,'Det saknas frågor för den här fasen.');return {...shuffle(xs,rng).sort((x,y)=>Number(used.has(canonical(x)))-Number(used.has(canonical(y)))||Number(a.usedIds.includes(x.id))-Number(a.usedIds.includes(y.id))||(counts.get(canonical(x))||0)-(counts.get(canonical(y))||0)||(a.subjectCounts[x.subject]||0)-(a.subjectCounts[y.subject]||0))[0]}};
 const first=pick(eligible.filter(q=>weak.includes(q.subject)));
 const second=pick(eligible.filter(q=>!weak.includes(q.subject)&&q.subject!==first.subject));
 a.offers=shuffle([first,second].map(q=>({...q,options:shuffle(q.options,rng)})),rng);a.selected=null;a.feedback=null;a.stage='offer';a.turn=++s.seq;
}
function start(s,id,pool,rng=Math.random){check(!s.active&&unlocked(s,id),'Besegra föregående boss eller fortsätt din kamp.');s.active={boss:id,phase:0,hp:0,step:0,wrong:0,retries:0,correct:0,usedGroups:[],usedIds:[],subjectCounts:{},stage:'offer',offers:[],selected:null,feedback:null,turn:0};s.active.hp=maxHp(s.active);offers(s,pool,rng)}
function requireStage(s,stage,turn){const a=s.active;check(a&&a.stage===stage&&a.turn===turn,'Det här draget är inte längre aktuellt.');return a}
function choose(s,i,turn){const a=requireStage(s,'offer',turn);check(i===0||i===1,'Välj en attack.');const q=a.offers[i],g=group(q);a.selected=i;a.stage='question';a.usedGroups.push(g);a.usedIds.push(q.id);a.subjectCounts[q.subject]=(a.subjectCounts[q.subject]||0)+1;s.seen[g]=(s.seen[g]||0)+1}
function answer(s,selected,turn){const a=requireStage(s,'question',turn),q=a.offers[a.selected];check(q.options.includes(selected),'Välj ett svarsalternativ.');const right=selected===q.answer,hit=right?damage(q.tier,phase(a)[2].includes(q.subject)):0;a.hp=Math.max(0,a.hp-hit);a.step++;if(right)a.correct++;else a.wrong++;a.feedback={selected,right,hit};a.stage='feedback';
 if(a.hp===0&&a.phase===2){a.stage='won';const prev=s.trophies[a.boss]||{wins:0,master:false,bestMistakes:null};s.trophies[a.boss]={wins:prev.wins+1,master:prev.master||(!a.wrong&&!a.retries),bestMistakes:Math.min(prev.bestMistakes??a.wrong,a.wrong)}}
}
function advance(s,pool,turn,rng=Math.random){const a=requireStage(s,'feedback',turn);if(a.hp===0){a.phase++;a.hp=maxHp(a);a.step=0}else if(a.step===5){a.retries++;a.hp=maxHp(a);a.step=0}offers(s,pool,rng)}
function leave(s){s.active=null}
function validate(s,profile){
 key(profile);check(obj(s)&&s.version===1&&s.profile===String(profile)&&num(s.seq)&&obj(s.seen)&&obj(s.trophies)&&own(s,'active'));
 for(const [k,v] of Object.entries(s.seen))check(k.includes(':')&&num(v,1));
 for(const [k,t] of Object.entries(s.trophies))check(getBoss(k)&&obj(t)&&num(t.wins,1)&&typeof t.master==='boolean'&&num(t.bestMistakes)&&(!t.master||t.bestMistakes===0)&&unlocked(s,k));
 const a=s.active;if(a===null)return s;
 check(obj(a)&&getBoss(a.boss)&&unlocked(s,a.boss)&&num(a.phase)&&a.phase<=2&&num(a.hp)&&a.hp<=maxHp(a)&&num(a.step)&&a.step<=5&&num(a.wrong)&&num(a.correct)&&num(a.retries)&&a.turn===s.seq&&num(a.turn,1)&&['offer','question','feedback','won'].includes(a.stage));
 check(Array.isArray(a.usedGroups)&&a.usedGroups.every(x=>typeof x==='string')&&Array.isArray(a.usedIds)&&a.usedIds.every(x=>typeof x==='string')&&a.usedGroups.length===a.usedIds.length&&obj(a.subjectCounts)&&Object.values(a.subjectCounts).every(x=>num(x,1))&&Object.values(a.subjectCounts).reduce((x,y)=>x+y,0)===a.usedIds.length);
 check(a.usedIds.length===a.correct+a.wrong+(a.stage==='question'?1:0));
 check(Array.isArray(a.offers)&&a.offers.length===2&&a.offers.every(q=>validQ(q,PROFILES[profile].grade,phase(a)[1]))&&a.offers[0].subject!==a.offers[1].subject&&a.offers.filter(q=>phase(a)[2].includes(q.subject)).length===1);
 if(a.stage==='offer'){check(a.selected===null&&a.feedback===null&&a.hp>0&&a.step<5)}
 else {check((a.selected===0||a.selected===1)&&a.usedIds.at(-1)===a.offers[a.selected].id&&a.usedGroups.at(-1)===group(a.offers[a.selected]));const q=a.offers[a.selected];if(a.stage==='question')check(a.feedback===null&&a.hp>0&&a.step<5);else{const f=a.feedback;check(obj(f)&&q.options.includes(f.selected)&&f.right===(f.selected===q.answer)&&f.hit===(f.right?damage(q.tier,phase(a)[2].includes(q.subject)):0)&&a.step>=1);if(a.stage==='won')check(a.hp===0&&a.phase===2&&s.trophies[a.boss]);else check(!(a.hp===0&&a.phase===2))}}
 return s;
}
function read(raw,profile){return raw===null?empty(profile):validate(JSON.parse(raw),profile)}
const api={PROFILES,BOSSES,key,empty,unlocked,damage,maxHp,phase,preparePool,start,choose,answer,advance,leave,validate,read};
if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.AABoss=api;
})(typeof globalThis!=='undefined'?globalThis:this);
