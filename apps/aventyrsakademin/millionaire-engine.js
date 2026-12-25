/* Standalone knowledge-game engine. No access to existing profiles or wallets. */
(function(root){'use strict';
const STEPS=[100,250,600,1200,2500,5000,9000,15000,25000,45000,80000,140000,250000,500000,1000000];
const TIERS=[1,1,1,2,2,3,3,3,3,4,4,4,5,5,5];
const MILESTONES={5:1,10:2,15:3}, LINES=['halve','hint','swap'];
const KEY='aventyrsakademin-millionaire-v1:';
const LABELS={mixed:'Blandade ämnen',matte:'Matematik',logik:'Logik',svenska:'Svenska',engelska:'Engelska',geografi:'Geografi',historia:'Historia',religion:'Religion',biologi:'Biologi',fysik:'Fysik',kemi:'Kemi',samhallskunskap:'Samhällskunskap',allmanbildning:'Allmänbildning',franska:'Franska',tyska:'Tyska'};
const PROFILES={9:{grade:3,name:'🦊 Äventyraren'},11:{grade:5,name:'🐉 Upptäckaren'},12:{grade:6,name:'🦉 Forskaren'},adult:{grade:20,name:'👑 Mästaren'}};
const shuffle=(xs,rng=Math.random)=>{const a=[...xs];for(let i=a.length-1;i>0;i--){const j=Math.floor(rng()*(i+1));[a[i],a[j]]=[a[j],a[i]]}return a};
const empty=()=>({version:1,earned:{},best:{},seen:{},round:null});
const tierFor=n=>TIERS[n];
const scoreFor=n=>STEPS[n-1]||0;
function failScore(n){return scoreFor(n>=10?10:n>=5?5:0)}
// BEGIN GENERATED QUALITY EXPLANATIONS 2.59
const explanationReview259={"matte-22-p3":["Vad är 7 + 8?","15","Addera talen.","7 + 8 = 15. Dela 8 i 3 och 5: 7 + 3 blir 10 och ytterligare 5 blir 15."],"matte-23-p2":["Vad är 6% av 2?","0.12","Procent betyder hundradelar.","Sex procent är 6 av 100, alltså 0,06. Multiplicera 2 med 0,06: 0,12."],"matte-g5-mirror-15-p-2":["Vad är 6% av 2?","0.12","Procent betyder hundradelar.","Sex procent är 6 av 100, alltså 0,06. Multiplicera 2 med 0,06: 0,12."],"svenska-3-p1":["Vilket ord är stavat rätt?","stjärna","Ordet stavas stjärna.","Stjärna skrivs med stj, trots att de tre bokstäverna tillsammans bildar ett sj-ljud. Jämför med stjäla."],"svenska-15-p4-r28":["Du vill övertyga skolan om att införa en läshörna. Vilket argument ger bäst stöd åt förslaget?","En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.","Argumentet kopplar förslaget till en konkret möjlig nytta.","Ett argument förklarar varför förslaget är bra. Här kopplas läshörnan till bättre koncentration, vilket kan hjälpa elever att läsa."],"engelska-1-p2":["What does “behind” mean?","bakom","Behind betyder bakom.","Behind betyder bakom. Till exempel: The cat is behind the chair = Katten är bakom stolen."],"engelska-24-p7-r29":["Which reply best answers “Why are you learning English?”","Because I want to talk to people in other countries.","Why frågar varför; because inleder ett skäl.","Why frågar efter orsaken. Because betyder eftersom och inleder därför ett svar som förklarar varför man lär sig engelska."],"geografi-24-p6-v30":["Vilken världsdel ligger på jordens allra sydligaste del?","Antarktis","Antarktis omger Sydpolen.","Antarktis ligger runt Sydpolen och är en världsdel. Arktis ligger runt Nordpolen och består till stor del av hav."],"geografi-6-p1":["Vad betyder ett samhälles sårbarhet inför en naturfara?","Hur lätt samhället kan drabbas och hur svårt det är att hantera följderna","Sårbarhet påverkas bland annat av byggnader, beredskap, ekonomi och människors möjligheter.","Sårbarhet handlar om hur känsligt ett samhälle är när en fara inträffar. Till exempel kan ett område med dåligt byggnadsskydd och liten möjlighet till hjälp få större skador av samma storm."],"historia-14-p1-r31":["Vad betyder emigration i svensk historia under 1800-talet?","Att människor flyttade från Sverige till andra länder","Emigration betyder utvandring.","Emigration betyder utvandring från ett land. Immigration betyder invandring till ett land. På 1800-talet utvandrade många svenskar."],"religion-25-p2":["Vad kallas islams fastemånad?","Ramadan","Ramadan är fastemånaden.","Ramadan är en månad i den muslimska kalendern då många muslimer fastar från gryning till solnedgång. Det finns undantag från fastan."],"biology-repeatfix-g3-1":["Vad visar en enkel näringskedja?","Hur energi förs vidare när organismer äter varandra","En näringskedja visar hur energi förs vidare mellan organismer.","En näringskedja visar hur energi förs vidare från en organism till nästa, till exempel gräs → hare → räv."],"bio6-v23-b6-q6":["Vad är antibiotikaresistens?","När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade","Resistens gäller bakterier som inte längre påverkas tillräckligt av vissa antibiotika.","Antibiotika kan döda eller hämma känsliga bakterier. Resistenta bakterier påverkas mindre och kan överleva och föröka sig. Det är bakterierna, inte människan, som är resistenta."],"fysik-20-p3-r35":["Vad anger strömstyrkan i en krets?","Hur mycket elektrisk laddning som passerar per sekund","Strömstyrka beskriver laddningsflöde och mäts i ampere.","Strömstyrka är hur mycket elektrisk laddning som passerar en punkt varje sekund. En ampere motsvarar en coulomb per sekund."],"kemi-8-p1-r36":["Vad är en legering, till exempel brons?","Ett metalliskt material av minst två grundämnen","Legeringar kan kombineras för att få önskade materialegenskaper.","En legering är ett metalliskt material som innehåller minst två grundämnen, varav minst ett är en metall. Brons består vanligtvis huvudsakligen av koppar och tenn."],"samhällskunskap-1-p10":["Vad bör den som leder klassrådet göra när två elever vill tala?","Ge båda möjlighet att tala i tur och ordning","Att lyssna på fler hjälper gruppen att förstå olika förslag.","När båda får tala i tur och ordning får klassrådet höra fler åsikter. Det gör mötet mer rättvist och hjälper gruppen att fatta genomtänkta beslut."],"fr-1-p4":["Vad betyder ”Merci”?","Tack","Merci betyder tack.","Merci betyder tack på franska. Merci beaucoup betyder tack så mycket."],"de-1-p1":["Vad betyder ”Hallo” på tyska?","Hej","Hallo betyder hej.","Hallo betyder hej på tyska och används som en vanlig hälsning. Guten Tag är en något mer formell hälsning."],"adult-matte-01-q01":["Beräkna 17 + 3 × 6.","35","Multiplicera först: 3 × 6 = 18. Lägg sedan till 17.","Multiplikation går före addition: 3 × 6 = 18, sedan 17 + 18 = 35. Om additionen skulle göras först behövs parenteser."],"adult-logik-01-q01":["Vilket tal fortsätter följden 5, 10, 15, 20 om skillnaden är konstant?","25","Varje steg ökar med 5. Nästa tal är 25.","Skillnaden mellan två följande tal är alltid 5. Därför fortsätter följden med 20 + 5 = 25."],"adult-geografi-01-q01-r472":["Vilket land gränsar till både Spanien och Frankrike i Pyrenéerna?","Andorra","Andorra är en liten stat mellan Spanien och Frankrike.","Andorra ligger i bergskedjan Pyrenéerna mellan Frankrike och Spanien och har landgräns till båda länderna."],"adult-historia-02-q04-r472":["Vilken medeltida union förenade Danmark, Norge och Sverige under en gemensam monark?","Kalmarunionen","Unionen upprättades 1397.","Kalmarunionen etablerades 1397 och förenade de tre nordiska kungarikena under en gemensam monark, även om deras lagar och institutioner inte blev identiska."],"adult-fysik-05-q02":["Hur förändras hydrostatiskt tryck med djupet i en homogen vätska?","Ökar linjärt","Tryckskillnaden är ρgh.","Vätskans övertryck på djupet h är ρgh, där ρ är densitet och g tyngdacceleration. Vid konstant densitet ökar övertrycket linjärt med djupet."],"adult-fysik-05-q04":["Vad mäter densitet?","Massa per volym","SI-enheten är kg/m³.","Densitet är massa per volym, ρ = m/V. SI-enheten är kg/m³; två lika stora föremål kan ha olika massa om deras densitet skiljer sig."],"adult-kemi-04-q01":["Vad betecknar pH ungefär i en utspädd vattenlösning?","Negativa tiologaritmen av vätejonaktiviteten","Lägre pH betyder högre vätejonaktivitet.","pH definieras som minus tiologaritmen av vätejonaktiviteten. En sänkning med en pH-enhet innebär tio gånger högre vätejonaktivitet."],"adult-kemi-01-q01-r472":["Vad anger atomnumret i periodiska systemet?","Protonantal","Protonantalet bestämmer grundämnet.","Atomnumret anger protonantalet i atomkärnan. Isotoper av samma grundämne har samma protonantal men olika antal neutroner."],"adult-biologi-02-q02":["Vad är genotyp?","En individs genetiska sammansättning vid ett eller flera loci","Fenotypen påverkas ofta också av miljön.","Genotypen beskriver den genetiska sammansättningen, till exempel vilka alleler som finns vid ett visst locus. Fenotypen är observerbara egenskaper som kan påverkas av både genotyp och miljö."],"adult-biologi-05-q06":["Vilken vävnad förbinder skelettmuskel med ben?","Sena","Senor överför muskelkraft.","Senor överför kraft från skelettmuskler till skelettet. Ledband förbinder i stället främst ben med ben och stabiliserar leder."],"adult-samhallskunskap-05-q01-a47":["Vilken skillnad finns mellan Europeiska rådet och Europeiska unionens råd?","Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar","Organen har olika deltagare och uppgifter även om namnen liknar varandra.","Europeiska rådet består bland annat av medlemsländernas stats- och regeringschefer och anger EU:s övergripande politiska riktning. Europeiska unionens råd samlar medlemsländernas ministrar och deltar bland annat i lagstiftningen."],"adult-allmanbildning-12-q08":["Vad är ett skjutmått främst avsett för?","Mätning av bland annat yttre, inre och djupmått","Verktyget har käftar och ofta en djupmätare.","Skjutmåttet har yttre och inre mätkäftar samt ofta en djupmätare. Det används för att mäta exempelvis diameter, bredd och håldjup."],"adult-allmanbildning-01-q05":["Vilken konstnär målade Nattvakten?","Rembrandt","Gruppporträttet målades 1642.","Nattvakten målades av Rembrandt 1642. Det är ett grupporträtt av ett nederländskt borgargarde från den nederländska guldåldern."],"adult-engelska-05-q08-r49":["Choose the modal expressing obligation: We ___ finish before noon; it is a compulsory deadline.","must","Must expresses obligation.","Must expresses a strong obligation: the deadline is compulsory. May expresses permission or possibility, and might expresses possibility."]};
function reviewedExplanation259(q){const r=explanationReview259[q.id];return r&&r[0]===q.question&&r[1]===q.answer&&r[2]===q.explanation?{...q,explanation:r[3]}:q}
// END GENERATED QUALITY EXPLANATIONS 2.59
// BEGIN GENERATED CONCEPT ALIASES 2.59
const reviewedConceptAliases259={"matte-18-p3":"matte-18-p3","matte-block-18-d4":"matte-18-p3","matte-block-18-d5":"matte-18-p3","matte-20-p8":"matte-18-p3","matte-18-p8":"matte-18-p8","matte-18-p9":"matte-18-p8","matte-18-p10":"matte-18-p8","matte-19-p1":"matte-18-p8","matte-19-p2":"matte-18-p8","matte-20-p9":"matte-18-p8","matte-19-p3":"matte-19-p3","matte-block-19-d4":"matte-19-p3","matte-block-19-d5":"matte-19-p3","matte-20-p10":"matte-19-p3","matte-19-p8":"matte-19-p8","matte-19-p9":"matte-19-p8","matte-19-p10":"matte-19-p8","matte-20-p1":"matte-19-p8","matte-20-p2":"matte-19-p8","matte-20-p3":"matte-20-p3","matte-block-20-d4":"matte-20-p3","matte-block-20-d5":"matte-20-p3","matte-26-p3":"matte-26-p3","matte-26-p4":"matte-26-p3","matte-26-p5":"matte-26-p3","matte-26-p6":"matte-26-p3","matte-26-p7":"matte-26-p3","matte-26-p8":"matte-26-p8","matte-26-p9":"matte-26-p8","matte-26-p10":"matte-26-p8","matte-31-p3":"matte-31-p3","matte-31-p4":"matte-31-p3","matte-31-p5":"matte-31-p3","matte-31-p6":"matte-31-p3","matte-31-p7":"matte-31-p3","matte-31-p8":"matte-31-p3","matte-45-p1":"matte-45-p1","matte-45-p2":"matte-45-p1","matte-45-p3":"matte-45-p1","matte-45-p4":"matte-45-p1","matte-45-p5":"matte-45-p1","matte-45-p6":"matte-45-p1","matte-2-p7":"matte-2-p7","matte-2-p8":"matte-2-p7","matte-2-p9":"matte-2-p7","matte-2-p10":"matte-2-p7","matte-3-p1":"matte-2-p7","matte-3-p2":"matte-2-p7","matte-10-p5":"matte-10-p5","matte-10-p6":"matte-10-p5","matte-10-p7":"matte-10-p5","matte-10-p8":"matte-10-p5","matte-10-p9":"matte-10-p5","matte-11-p5":"matte-10-p5","matte-10-p10":"matte-10-p10","matte-11-p1":"matte-10-p10","matte-11-p2":"matte-10-p10","matte-11-p3":"matte-10-p10","matte-11-p4":"matte-10-p10","matte-11-p6":"matte-10-p10","matte-23-p4":"matte-23-p4","matte-23-p5":"matte-23-p4","matte-23-p6":"matte-23-p4","matte-23-p7":"matte-23-p4","matte-23-p8":"matte-23-p4","matte-24-p9":"matte-23-p4","matte-23-p9":"matte-23-p9","matte-23-p10":"matte-23-p9","matte-24-p1":"matte-23-p9","matte-24-p2":"matte-23-p9","matte-24-p3":"matte-23-p9","matte-24-p10":"matte-23-p9","matte-24-p4":"matte-24-p4","matte-24-p5":"matte-24-p4","matte-24-p6":"matte-24-p4","matte-24-p7":"matte-24-p4","matte-24-p8":"matte-24-p4","matte-38-p2":"matte-38-p2","matte-38-p3":"matte-38-p2","matte-38-p4":"matte-38-p2","matte-38-p5":"matte-38-p2","matte-38-p6":"matte-38-p2","matte-38-p7":"matte-38-p2","matte-41-p1":"matte-41-p1","matte-41-p2":"matte-41-p1","matte-41-p3":"matte-41-p1","matte-41-p4":"matte-41-p1","matte-41-p5":"matte-41-p1","matte-42-p6":"matte-41-p1","matte-41-p6":"matte-41-p6","matte-41-p7":"matte-41-p6","matte-41-p8":"matte-41-p6","matte-41-p9":"matte-41-p6","matte-41-p10":"matte-41-p6","matte-42-p7":"matte-41-p6","matte-42-p1":"matte-42-p1","matte-42-p2":"matte-42-p1","matte-42-p3":"matte-42-p1","matte-42-p4":"matte-42-p1","matte-42-p5":"matte-42-p1","matte-42-p8":"matte-42-p1","matte-g5-mirror-2-p-7":"matte-g5-mirror-2-p-7","matte-g5-mirror-2-p-8":"matte-g5-mirror-2-p-7","matte-g5-mirror-2-p-9":"matte-g5-mirror-2-p-7","matte-g5-mirror-2-p-10":"matte-g5-mirror-2-p-7","matte-g5-mirror-3-p-1":"matte-g5-mirror-2-p-7","matte-g5-mirror-3-p-2":"matte-g5-mirror-2-p-7","matte-g5-mirror-10-p-5":"matte-g5-mirror-10-p-5","matte-g5-mirror-10-p-6":"matte-g5-mirror-10-p-5","matte-g5-mirror-10-p-7":"matte-g5-mirror-10-p-5","matte-g5-mirror-10-p-8":"matte-g5-mirror-10-p-5","matte-g5-mirror-10-p-9":"matte-g5-mirror-10-p-5","matte-g5-mirror-11-p-5":"matte-g5-mirror-10-p-5","matte-g5-mirror-10-p-10":"matte-g5-mirror-10-p-10","matte-g5-mirror-11-p-1":"matte-g5-mirror-10-p-10","matte-g5-mirror-11-p-2":"matte-g5-mirror-10-p-10","matte-g5-mirror-11-p-3":"matte-g5-mirror-10-p-10","matte-g5-mirror-11-p-4":"matte-g5-mirror-10-p-10","matte-g5-mirror-11-p-6":"matte-g5-mirror-10-p-10","matte-g5-mirror-15-p-4":"matte-g5-mirror-15-p-4","matte-g5-mirror-15-p-5":"matte-g5-mirror-15-p-4","matte-g5-mirror-15-p-6":"matte-g5-mirror-15-p-4","matte-g5-mirror-15-p-7":"matte-g5-mirror-15-p-4","matte-g5-mirror-15-p-8":"matte-g5-mirror-15-p-4","matte-g5-mirror-16-p-9":"matte-g5-mirror-15-p-4","matte-g5-mirror-15-p-9":"matte-g5-mirror-15-p-9","matte-g5-mirror-15-p-10":"matte-g5-mirror-15-p-9","matte-g5-mirror-16-p-1":"matte-g5-mirror-15-p-9","matte-g5-mirror-16-p-2":"matte-g5-mirror-15-p-9","matte-g5-mirror-16-p-3":"matte-g5-mirror-15-p-9","matte-g5-mirror-16-p-10":"matte-g5-mirror-15-p-9","matte-g5-mirror-16-p-4":"matte-g5-mirror-16-p-4","matte-g5-mirror-16-p-5":"matte-g5-mirror-16-p-4","matte-g5-mirror-16-p-6":"matte-g5-mirror-16-p-4","matte-g5-mirror-16-p-7":"matte-g5-mirror-16-p-4","matte-g5-mirror-16-p-8":"matte-g5-mirror-16-p-4","matte-g5-mirror-20-p-2":"matte-g5-mirror-20-p-2","matte-g5-mirror-20-p-3":"matte-g5-mirror-20-p-2","matte-g5-mirror-20-p-4":"matte-g5-mirror-20-p-2","matte-g5-mirror-20-p-5":"matte-g5-mirror-20-p-2","matte-g5-mirror-20-p-6":"matte-g5-mirror-20-p-2","matte-g5-mirror-20-p-7":"matte-g5-mirror-20-p-2","matte-g5-mirror-23-p-1":"matte-g5-mirror-23-p-1","matte-g5-mirror-23-p-2":"matte-g5-mirror-23-p-1","matte-g5-mirror-23-p-3":"matte-g5-mirror-23-p-1","matte-g5-mirror-23-p-4":"matte-g5-mirror-23-p-1","matte-g5-mirror-23-p-5":"matte-g5-mirror-23-p-1","matte-g5-mirror-24-p-6":"matte-g5-mirror-23-p-1","matte-g5-mirror-23-p-6":"matte-g5-mirror-23-p-6","matte-g5-mirror-23-p-7":"matte-g5-mirror-23-p-6","matte-g5-mirror-23-p-8":"matte-g5-mirror-23-p-6","matte-g5-mirror-23-p-9":"matte-g5-mirror-23-p-6","matte-g5-mirror-23-p-10":"matte-g5-mirror-23-p-6","matte-g5-mirror-24-p-7":"matte-g5-mirror-23-p-6","matte-g5-mirror-24-p-1":"matte-g5-mirror-24-p-1","matte-g5-mirror-24-p-2":"matte-g5-mirror-24-p-1","matte-g5-mirror-24-p-3":"matte-g5-mirror-24-p-1","matte-g5-mirror-24-p-4":"matte-g5-mirror-24-p-1","matte-g5-mirror-24-p-5":"matte-g5-mirror-24-p-1","matte-g5-mirror-24-p-8":"matte-g5-mirror-24-p-1","matte-bredd-6-4-0":"matte-bredd-6-4-0","matte-bredd-6-4-10":"matte-bredd-6-4-0","matte-bredd-6-4-2":"matte-bredd-6-4-0","matte-bredd-6-4-4":"matte-bredd-6-4-0","matte-bredd-6-4-6":"matte-bredd-6-4-0","matte-bredd-6-4-8":"matte-bredd-6-4-0","matte-bredd-3-4-1":"matte-bredd-3-4-1","matte-bredd-3-4-3":"matte-bredd-3-4-1","matte-bredd-3-4-5":"matte-bredd-3-4-1","matte-bredd-3-4-7":"matte-bredd-3-4-1","matte-bredd-3-4-9":"matte-bredd-3-4-1","matte-bredd-5-4-1":"matte-bredd-5-4-1","matte-bredd-5-4-3":"matte-bredd-5-4-1","matte-bredd-5-4-5":"matte-bredd-5-4-1","matte-bredd-5-4-7":"matte-bredd-5-4-1","matte-bredd-5-4-9":"matte-bredd-5-4-1","svenska-16-p6":"svenska-16-p6","svenska-16-p9":"svenska-16-p6"};
// END GENERATED CONCEPT ALIASES 2.59
function buildPool(cat,bank,grade){
 const src=new Map(), profile=cat.profiles[String(grade)];
 if(!profile)throw Error('Profil saknas');
 for(const [sid,s] of Object.entries(bank.subjects))for(const b of s.blocks)if(b.grade===grade)for(const q of [...b.practiceQuestions,...b.diagnostic.questions,...(b.practiceAlternatives||[])])src.set(q.id,{...q,subject:sid,topic:q.topic||b.title});
 for(const q of cat.authored)if((q.grade??20)===grade)src.set(q.id,q);
 const pool=[];
 for(const [sid,entries] of Object.entries(profile))for(const [id,tier,group] of entries){
  const source=src.get(id),q=source&&reviewedExplanation259(source);if(!q||q.subject!==sid||q.options?.length!==4||!q.options.includes(q.answer))throw Error('Frågeversionen matchar inte: '+id);
  pool.push({id,subject:sid,tier,group,question:q.question,options:[...q.options],answer:q.answer,explanation:q.explanation,hint:q.hint||null,topic:q.topic||LABELS[sid],fresh:['new-authored-2.53','new-authored-2.55'].includes(q.source)});
 }
 // Union the existing catalog group with explicitly reviewed paraphrase groups.
 // Keep original group IDs unchanged for saved snapshots and other catalogs.
 const previous=Object.fromEntries(Object.entries(bank.__revisionReplacements||{}).filter(([,e])=>e.equivalent).map(([id,e])=>[e.id,id]));
 for(const q of pool)if(previous[q.id])q.previousId=previous[q.id];
 const parent=new Map(),find=k=>{if(!parent.has(k))parent.set(k,k);let p=parent.get(k);while(p!==parent.get(p))p=parent.get(p);parent.set(k,p);return p};
 const join=(a,b)=>{a=find(a);b=find(b);if(a!==b)parent.set(a<b?b:a,a<b?a:b)};
 for(const q of pool){const alias=reviewedConceptAliases259[q.id]||reviewedConceptAliases259[q.previousId];if(alias)join(q.subject+'|'+q.group,q.subject+'|review:'+alias)}
 for(const q of pool)q.conceptGroup=find(q.subject+'|'+q.group);
 return pool;
}
const conceptGroup=q=>q.conceptGroup||q.subject+'|'+q.group;
function snapshot(q,rng){return {...q,options:shuffle(q.options,rng)}}
// Derive group history from existing per-ID records; no storage migration or lost history.
function latestSeen(q,seen){const a=seen[q.id],b=q.previousId&&seen[q.previousId];return b&&(!a||b.at>a.at)?b:a}
function groupHistory(pool,seen){
 const groups=new Map();
 for(const q of pool){const item=latestSeen(q,seen);if(!item||!Number.isFinite(item.at))continue;
  const key=conceptGroup(q),old=groups.get(key);
  if(!old||item.at>old.at)groups.set(key,item);
 }
 return groups;
}
function ranked(pool,seen,rng,now,groups){
 const own=q=>latestSeen(q,seen),group=q=>groups.get(conceptGroup(q));
 // First truly new concepts, then wrong answers due for review, then unused
 // variants of a previously seen concept, then least recently seen repeats.
 const rank=q=>!group(q)?0:own(q)?.wrong&&now-own(q).at>=86400000?1:!own(q)?2:3;
 return shuffle(pool,rng).sort((a,b)=>rank(a)-rank(b)
  ||(rank(a)===0?Number(b.fresh)-Number(a.fresh):0)
  ||(group(a)?.at??0)-(group(b)?.at??0)
  ||(own(a)?.at??0)-(own(b)?.at??0));
}
function selectRound(pool,mode,seen={},rng=Math.random,now=Date.now()){
 const candidates=pool.filter(q=>mode==='mixed'||q.subject===mode);
 const picked=[],ids=new Set(),groups=new Set(),subjects={},history=groupHistory(pool,seen);
 // Select across tiers with limited repetition of mathematical templates and balanced mixed subjects.
 for(const tier of TIERS){
  let eligible=ranked(candidates.filter(q=>q.tier===tier&&!ids.has(q.id)),seen,rng,now,history);
  const unique=eligible.filter(q=>!groups.has(conceptGroup(q)));if(unique.length)eligible=unique;
  if(mode==='mixed')eligible.sort((a,b)=>(subjects[a.subject]||0)-(subjects[b.subject]||0));
  const q=eligible[0];if(!q)throw Error('För få distinkta frågor i området.');
  picked.push(snapshot(q,rng));ids.add(q.id);groups.add(conceptGroup(q));subjects[q.subject]=(subjects[q.subject]||0)+1;
 }
 return picked;
}
function start(profile,mode,pool,state,rng=Math.random,now=Date.now(),timed=false){
 const grade=PROFILES[profile]?.grade;if(!grade||state.round&&!state.round.done)throw Error('Fortsätt den pågående omgången först.');
 const questions=selectRound(pool,mode,state.seen,rng,now);
 state.round={profile,mode,grade,questions,index:0,correct:0,lines:[],swaps:[],extra:grade!==20,excluded:[],hint:false,results:[],feedback:null,done:false,score:0,reason:null,timed:grade===20&&!!timed,deadline:grade===20&&timed?now+60000:null};
 return state.round;
}
function mark(state,q,wrong,now){
 state.seen[q.id]={at:now,wrong};
 const keys=Object.keys(state.seen);if(keys.length>5000)for(const k of keys.sort((a,b)=>state.seen[a].at-state.seen[b].at).slice(0,keys.length-5000))delete state.seen[k];
}
function finish(state,reason){
 const r=state.round;if(!r||r.done)return false;
 r.done=true;r.reason=reason;r.deadline=null;
 r.score=reason==='wrong'||reason==='timeout'?failScore(r.correct):scoreFor(r.correct);
 const candidate={score:r.score,lines:r.lines.length,correct:r.correct};
 const previous=state.best[r.mode];
 if(!previous||compare(candidate,previous)<0)state.best[r.mode]=candidate;
 return true;
}
function compare(a,b){return b.score-a.score||a.lines-b.lines}
function board(rows){const sorted=[...rows].sort(compare);return sorted.map((r,i)=>({...r,rank:i&&compare(r,sorted[i-1])===0?0:i+1})).map((r,i,all)=>({...r,rank:r.rank||all.slice(0,i).reverse().find(x=>x.rank)?.rank||1}))}
function credit(state,r){
 const n=r.correct,nReward=MILESTONES[n];if(!nReward)return;
 const key=r.mode+':'+n;if(!state.earned[key]){state.earned[key]=nReward;}
}
function active(state){const r=state.round;if(!r||r.done||r.feedback)throw Error('Ingen aktiv fråga.');return r}
function answer(state,selected,now=Date.now()){
 const r=active(state),q=r.questions[r.index];if(!q.options.includes(selected)||r.excluded.includes(selected))throw Error('Ogiltigt alternativ.');
 if(r.timed&&now>=r.deadline){expire(state,now);return;}
 const right=selected===q.answer;
 mark(state,q,!right,now);
 r.results.push({id:q.id,question:q.question,selected,answer:q.answer,explanation:q.explanation,right});
 if(!right&&r.extra){r.extra=false;r.excluded.push(selected);r.feedback={retry:true,right:false};return;}
 if(right){r.correct++;credit(state,r);r.feedback={retry:false,right:true};if(r.correct===15){finish(state,'win');return;}}
 else{r.feedback={retry:false,right:false};finish(state,'wrong');return;}
 r.deadline=null;
}
function next(state,now=Date.now()){
 const r=state.round;if(!r||r.done||!r.feedback)return false;
 if(!r.feedback.retry){r.index++;r.excluded=[];r.hint=false;}
 r.feedback=null;r.deadline=r.timed?now+60000:null;return true;
}
function expire(state,now=Date.now()){
 const r=state.round;if(!r||r.done||r.feedback||!r.timed||now<r.deadline)return false;
 const q=r.questions[r.index];mark(state,q,true,now);r.results.push({id:q.id,question:q.question,selected:'Tiden gick ut',answer:q.answer,explanation:q.explanation,right:false});r.feedback={right:false,retry:false};return finish(state,'timeout');
}
function clue(q){
 if(q.hint)return q.hint;
 const topic=q.topic||LABELS[q.subject],norm=s=>String(s).toLowerCase().replace(/[^\p{L}\p{N}]+/gu,' ').trim();
 const safe=q.options.some(a=>norm(a)&&norm(topic).includes(norm(a)))?'':topic;
 const tips={matte:'Skriv upp vad som är känt och räkna i rätt ordning.',logik:'Pröva alternativen mot samtliga villkor.',engelska:'Läs hela meningen och kontrollera betydelse och grammatik.',franska:'Tänk på ordklass, genus och sammanhang.',tyska:'Tänk på ordklass, genus och sammanhang.',historia:'Placera händelserna eller personerna i rätt epok.',geografi:'Tänk på läget och sambandet mellan plats och omgivning.',fysik:'Använd rätt fysikalisk princip och kontrollera enheterna.',kemi:'Tänk på partiklarnas egenskaper och hur de reagerar.',biologi:'Tänk på vilken biologisk funktion som efterfrågas.',samhallskunskap:'Skilj mellan begreppets definition och dess konsekvenser.',svenska:'Läs sammanhanget och jämför begreppen.',religion:'Skilj på tradition, praktik och trosuppfattning.'};
 return (safe?'Område: '+safe+'. ':'')+(tips[q.subject]||'Fundera på vilket sammanhang frågan avser.');
}
function lifeline(state,type,pool,rng=Math.random,now=Date.now()){
 const r=active(state);if(!LINES.includes(type)||r.lines.includes(type))return false;
 if(r.timed&&now>=r.deadline){expire(state,now);return false;}
 const q=r.questions[r.index];
 if(type==='halve'){
  const wrong=shuffle(q.options.filter(a=>a!==q.answer&&!r.excluded.includes(a)),rng);
  if(wrong.length<=1)return false;
  r.excluded.push(...wrong.slice(0,wrong.length-1));
 }else if(type==='hint'){r.hint=true;}
 else{
  // Disallow swapping after a wrong answer or after another lifeline altered this question.
  if(r.excluded.length||r.hint)return false;
  const oldIDs=new Set([...r.questions.map(x=>x.id),...r.swaps]),byId=new Map(pool.map(x=>[x.id,x])),groups=new Set(r.questions.map(x=>conceptGroup(byId.get(x.id)||x)));
  const candidates=ranked(pool.filter(x=>x.tier===q.tier&&(r.mode==='mixed'||x.subject===r.mode)&&!oldIDs.has(x.id)&&!oldIDs.has(x.previousId)),state.seen,rng,now,groupHistory(pool,state.seen));
  const replacement=candidates.find(x=>!groups.has(conceptGroup(x)))||candidates[0];if(!replacement)return false;
  r.swaps.push(q.id);mark(state,q,false,now);r.questions[r.index]=snapshot(replacement,rng);
 }
 r.lines.push(type);return true;
}
function cashOut(state,now=Date.now()){const r=state.round;if(!r||r.done||r.feedback?.retry)return false;if(expire(state,now))return true;return finish(state,'cashout')}
function stars(state){return Object.values(state.earned).reduce((a,b)=>a+b,0)}
function read(storage,profile){const raw=storage.getItem(KEY+profile);if(!raw)return empty();const s=JSON.parse(raw);if(s?.version!==1||!s.earned||!s.best||!s.seen)throw Error('Sparfilen kan inte läsas. Den har bevarats.');return s}
function save(storage,profile,state){storage.setItem(KEY+profile,JSON.stringify(state))}
const api={STEPS,TIERS,MILESTONES,LINES,KEY,LABELS,PROFILES,empty,buildPool,selectRound,start,answer,next,expire,lifeline,clue,cashOut,scoreFor,failScore,compare,board,stars,read,save};
if(typeof module==='object'&&module.exports)module.exports=api;else root.AAMillionaire=api;
})(typeof globalThis==='object'?globalThis:this);
