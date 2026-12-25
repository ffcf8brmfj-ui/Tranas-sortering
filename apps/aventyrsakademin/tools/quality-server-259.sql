-- 2.59 draft; isolated CI until release approval. No updates of question snapshots or scores.
create or replace function aa_league.duel_pick(mid uuid,pos integer,wanted_tier integer,wanted_subject text default null)
 returns boolean language plpgsql set search_path='' as $$
begin
 insert into aa_league.duel_questions(match_id,position,question_id,subject,tier,family_key,prompt,options,answer,explanation)
 select mid,pos,c.id,c.subject,c.tier,c.family_key,c.prompt,array(select o from unnest(c.options) o order by random()),c.answer,c.explanation
 from aa_league.duel_catalog c
 left join (
   select q.family_key,count(*) n,max(p.accepted_at) last_at
   from (
     select m.id,m.accepted_at
     from aa_league.duel_matches m join aa_league.duel_matches current_match on current_match.id=mid
     where m.id<>mid and m.group_id=current_match.group_id
       and m.accepted_at is not null
       and (m.challenger in(current_match.challenger,current_match.opponent)
         or m.opponent in(current_match.challenger,current_match.opponent))
     order by m.accepted_at desc,m.id limit 20
   ) p join aa_league.duel_questions q on q.match_id=p.id
   group by q.family_key
 ) history on history.family_key=c.family_key
 where c.tier=wanted_tier and (wanted_subject is null or c.subject=wanted_subject)
 and not exists(select 1 from aa_league.duel_questions q where q.match_id=mid and q.family_key=c.family_key)
 order by coalesce(history.n,0),history.last_at nulls first,random() limit 1;
 return found;
end $$;
create or replace function aa_private.fm_api(p_action text, p_payload jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare who record; checked record; cfg aa_private.fm_settings%rowtype; wk aa_private.fm_weeks%rowtype;
 q aa_private.fm_questions%rowtype; c aa_private.fm_catalog%rowtype;
 inv aa_private.fm_invites%rowtype; f uuid; monday date; chosen uuid; requested_goal int;
 reward_text text; bonus_flag boolean; choice text; current_question jsonb; feedback jsonb;
 extras jsonb:='{}'::jsonb; history jsonb; my_points bigint; adult_links jsonb;
begin
 if p_action is null or p_action not in('status','configure','pause','resume','invite','join','revoke','next','answer','celebrate')
 or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>4000 then raise invalid_parameter_value;end if;
 select * into strict who from aa_private.fm_identity();
 f:=who.family_id;
 if p_action='join' then
  if who.actor_kind<>'adult' then raise insufficient_privilege;end if;
  perform pg_advisory_xact_lock(hashtextextended('fm-adult:'||who.actor_id::text,0));
  select * into strict who from aa_private.fm_identity(); f:=who.family_id;
  if f is not null then raise invalid_parameter_value using message='Du är redan kopplad till ett familjeuppdrag';end if;
  if jsonb_typeof(p_payload->'code') is distinct from 'string' then raise invalid_parameter_value;end if;
  select * into inv from aa_private.fm_invites i where i.code=(p_payload->>'code')::uuid and not i.cancelled and i.redeemed_by is null and i.expires_at>clock_timestamp();
  if not found then raise insufficient_privilege using message='Koden är ogiltig eller har gått ut';end if;
  f:=inv.family_id;
 elsif f is null then
  if p_action<>'status' then raise insufficient_privilege;end if;
  return jsonb_build_object('role',who.actor_kind,'connected',false,'grade',who.grade);
 end if;
 -- All mutations within a family serialize, including invitations, locking answers and weekly rollover.
 perform pg_advisory_xact_lock(hashtextextended('fm:'||f::text,0));
 select * into strict checked from aa_private.fm_identity();
 if checked.actor_id is distinct from who.actor_id or checked.actor_kind is distinct from who.actor_kind or checked.family_id is distinct from who.family_id then raise insufficient_privilege;end if;
 monday:=date_trunc('week',clock_timestamp() at time zone 'Europe/Stockholm')::date;
 select * into cfg from aa_private.fm_settings s where s.family_id=f;
 if p_action='join' then
  if cfg.family_id is null or not cfg.enabled then raise insufficient_privilege;end if;
  select * into inv from aa_private.fm_invites i where i.code=inv.code and i.family_id=f and not i.cancelled and i.redeemed_by is null and i.expires_at>clock_timestamp() for update;
  if not found then raise insufficient_privilege using message='Koden är ogiltig eller har gått ut';end if;
  insert into aa_private.fm_adults(member_id,family_id) values(who.actor_id,f)
   on conflict(member_id) do update set family_id=excluded.family_id,revoked_at=null where aa_private.fm_adults.revoked_at is not null;
  if not found then raise insufficient_privilege;end if;
  update aa_private.fm_invites set redeemed_by=who.actor_id where code=inv.code;
 end if;
 if p_action in('configure','pause','resume','invite','revoke','celebrate') and who.actor_kind<>'parent' then raise insufficient_privilege;end if;
 if p_action='configure' then
  if jsonb_typeof(p_payload->'goal') is distinct from 'number' or (p_payload->>'goal') !~ '^[0-9]+$'
    or jsonb_typeof(p_payload->'reward') is distinct from 'string' or jsonb_typeof(p_payload->'bonus') is distinct from 'boolean' then raise invalid_parameter_value;end if;
  requested_goal:=(p_payload->>'goal')::int;reward_text:=btrim(p_payload->>'reward');bonus_flag:=(p_payload->>'bonus')::boolean;
  if requested_goal not between 5 and 10000 or char_length(reward_text)>160 then raise invalid_parameter_value;end if;
  -- Freeze a new week using the old settings before editing future settings.
  if cfg.family_id is not null and cfg.enabled then
   insert into aa_private.fm_weeks(family_id,week,goal,reward,bonus) values(f,monday,cfg.next_goal,cfg.next_reward,cfg.next_bonus) on conflict do nothing;
  end if;
  insert into aa_private.fm_settings(family_id,next_goal,next_reward,next_bonus) values(f,requested_goal,reward_text,bonus_flag)
   on conflict(family_id) do update set next_goal=excluded.next_goal,next_reward=excluded.next_reward,next_bonus=excluded.next_bonus;
 elsif p_action in('pause','resume') then
  if cfg.family_id is null then raise invalid_parameter_value;end if;
  update aa_private.fm_settings set enabled=(p_action='resume') where family_id=f;
  if p_action='pause' then update aa_private.fm_invites set cancelled=true where family_id=f and redeemed_by is null;end if;
 elsif p_action='invite' then
  if cfg.family_id is null or not cfg.enabled then raise insufficient_privilege;end if;
  update aa_private.fm_invites set cancelled=true where family_id=f and redeemed_by is null and not cancelled;
  insert into aa_private.fm_invites(family_id) values(f) returning * into inv;
  extras:=jsonb_build_object('invite_code',inv.code,'invite_expires',inv.expires_at);
 elsif p_action='revoke' then
  chosen:=(p_payload->>'member')::uuid;
  update aa_private.fm_adults set revoked_at=clock_timestamp() where family_id=f and member_id=chosen and revoked_at is null;
  if not found then raise insufficient_privilege;end if;
 elsif p_action='celebrate' then
  update aa_private.fm_weeks set celebrated=true where family_id=f and week=(p_payload->>'week')::date and points>=goal and reward<>'';
  if not found then raise insufficient_privilege;end if;
 end if;
 select * into cfg from aa_private.fm_settings s where s.family_id=f;
 if cfg.family_id is null then
  if p_action<>'status' then raise insufficient_privilege;end if;
  return jsonb_build_object('role',who.actor_kind,'connected',true,'configured',false,'grade',who.grade);
 end if;
 if cfg.enabled then
  insert into aa_private.fm_weeks(family_id,week,goal,reward,bonus) values(f,monday,cfg.next_goal,cfg.next_reward,cfg.next_bonus) on conflict do nothing;
 end if;
 select * into wk from aa_private.fm_weeks w where w.family_id=f and w.week=monday;
 if p_action in('next','answer') and (not cfg.enabled or wk.family_id is null) then raise insufficient_privilege using message='Familjeuppdraget är pausat';end if;
 if p_action='next' then
  select * into q from aa_private.fm_questions x where x.family_id=f and x.week=monday and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id and x.answered_at is null;
  if not found then
   -- Least-used question family first, then least-used subject; no repeats until exhaustion.
   -- One row per group chosen randomly; tiers are mixed within the verified age-specific pool.
   with used as (
    select x.subject,x.family_key,count(*) n from aa_private.fm_questions x
      where x.family_id=f and x.week=monday and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id group by 1,2
   ), subjects as (select used.subject,sum(n) n from used group by 1),
   prior as (
    select x.subject,x.family_key,count(*) n,max(x.asked_at) last_at
    from aa_private.fm_questions x
    where x.family_id=f and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id
      and x.grade=who.grade and x.week>=monday-56 and x.week<monday
    group by 1,2
   )
   select x.* into c from aa_private.fm_catalog x left join used h on h.subject=x.subject and h.family_key=x.family_key
   left join subjects s on s.subject=x.subject
   left join prior p on p.subject=x.subject and p.family_key=x.family_key where x.grade=who.grade
   order by coalesce(h.n,0),coalesce(p.n,0),coalesce(s.n,0),p.last_at nulls first,random() limit 1;
   if not found then raise exception 'Frågebanken är inte tillgänglig';end if;
   insert into aa_private.fm_questions(family_id,week,actor_kind,actor_id,grade,source_id,subject,family_key,prompt,options,answer,explanation)
   values(f,monday,who.actor_kind,who.actor_id,who.grade,c.id,c.subject,c.family_key,c.prompt,
   array(select v from unnest(c.options) v order by random()),c.answer,c.explanation);
  end if;
 elsif p_action='answer' then
  if jsonb_typeof(p_payload->'token') is distinct from 'string' or jsonb_typeof(p_payload->'selected') is distinct from 'string' then raise invalid_parameter_value;end if;
  chosen:=(p_payload->>'token')::uuid;choice:=p_payload->>'selected';
  select * into q from aa_private.fm_questions x where x.token=chosen and x.family_id=f and x.week=monday and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id for update;
  if not found then raise insufficient_privilege using message='Frågan är inte aktiv för dig denna vecka';end if;
  if q.answered_at is not null then
   if q.selected is distinct from choice then raise invalid_parameter_value using message='Svaret är redan låst';end if;
  else
   if not choice=any(q.options) then raise invalid_parameter_value;end if;
   update aa_private.fm_questions set selected=choice,answered_at=clock_timestamp() where token=chosen;
   if choice=q.answer then update aa_private.fm_weeks set points=points+1 where family_id=f and week=monday;end if;
  end if;
 end if;
 -- No children's labels, individual scores or answers are shared with other players.
 select * into wk from aa_private.fm_weeks w where w.family_id=f and w.week=monday;
 select count(*) into my_points from aa_private.fm_questions x where x.family_id=f and x.week=monday and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id and x.correct;
 if cfg.enabled then
  select * into q from aa_private.fm_questions x where x.family_id=f and x.week=monday and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id order by asked_at desc,token desc limit 1;
  if found then
   if q.answered_at is null then current_question:=jsonb_build_object('token',q.token,'subject',q.subject,'prompt',q.prompt,'options',q.options);
   else feedback:=jsonb_build_object('token',q.token,'prompt',q.prompt,'selected',q.selected,'correct',q.correct,'answer',q.answer,'explanation',q.explanation);end if;
  end if;
 end if;
 select coalesce(jsonb_agg(to_jsonb(h) order by h.week desc),'[]'::jsonb) into history from
  (select w.week,w.goal,w.points,w.reward,w.bonus,w.celebrated from aa_private.fm_weeks w where w.family_id=f and w.week<monday order by w.week desc limit 52) h;
 if who.actor_kind='parent' then
  select coalesce(jsonb_agg(jsonb_build_object('member',a.member_id,'name',m.name) order by m.name),'[]'::jsonb) into adult_links from aa_private.fm_adults a join aa_league.members m on m.id=a.member_id where a.family_id=f and a.revoked_at is null;
  extras:=extras||jsonb_build_object('settings',jsonb_build_object('goal',cfg.next_goal,'reward',cfg.next_reward,'bonus',cfg.next_bonus),'adults',adult_links);
 end if;
 return jsonb_build_object('role',who.actor_kind,'connected',true,'configured',true,'enabled',cfg.enabled,'grade',who.grade,
 'label',who.label,'week',case when wk.family_id is null then null else jsonb_build_object('week',wk.week,'goal',wk.goal,'points',wk.points,'reward',wk.reward,'bonus',wk.bonus,'celebrated',wk.celebrated) end,
 'my_points',my_points,'question',current_question,'feedback',feedback,'history',history)||extras;
end $$;
with edits(id,prompt,answer,old_explanation,new_explanation) as (values
('matte-22-p3','Vad är 7 + 8?','15','Addera talen.','7 + 8 = 15. Dela 8 i 3 och 5: 7 + 3 blir 10 och ytterligare 5 blir 15.'),
('matte-23-p2','Vad är 6% av 2?','0.12','Procent betyder hundradelar.','Sex procent är 6 av 100, alltså 0,06. Multiplicera 2 med 0,06: 0,12.'),
('matte-g5-mirror-15-p-2','Vad är 6% av 2?','0.12','Procent betyder hundradelar.','Sex procent är 6 av 100, alltså 0,06. Multiplicera 2 med 0,06: 0,12.'),
('svenska-3-p1','Vilket ord är stavat rätt?','stjärna','Ordet stavas stjärna.','Stjärna skrivs med stj, trots att de tre bokstäverna tillsammans bildar ett sj-ljud. Jämför med stjäla.'),
('svenska-15-p4-r28','Du vill övertyga skolan om att införa en läshörna. Vilket argument ger bäst stöd åt förslaget?','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.','Argumentet kopplar förslaget till en konkret möjlig nytta.','Ett argument förklarar varför förslaget är bra. Här kopplas läshörnan till bättre koncentration, vilket kan hjälpa elever att läsa.'),
('engelska-1-p2','What does “behind” mean?','bakom','Behind betyder bakom.','Behind betyder bakom. Till exempel: The cat is behind the chair = Katten är bakom stolen.'),
('engelska-24-p7-r29','Which reply best answers “Why are you learning English?”','Because I want to talk to people in other countries.','Why frågar varför; because inleder ett skäl.','Why frågar efter orsaken. Because betyder eftersom och inleder därför ett svar som förklarar varför man lär sig engelska.'),
('geografi-24-p6-v30','Vilken världsdel ligger på jordens allra sydligaste del?','Antarktis','Antarktis omger Sydpolen.','Antarktis ligger runt Sydpolen och är en världsdel. Arktis ligger runt Nordpolen och består till stor del av hav.'),
('geografi-6-p1','Vad betyder ett samhälles sårbarhet inför en naturfara?','Hur lätt samhället kan drabbas och hur svårt det är att hantera följderna','Sårbarhet påverkas bland annat av byggnader, beredskap, ekonomi och människors möjligheter.','Sårbarhet handlar om hur känsligt ett samhälle är när en fara inträffar. Till exempel kan ett område med dåligt byggnadsskydd och liten möjlighet till hjälp få större skador av samma storm.'),
('historia-14-p1-r31','Vad betyder emigration i svensk historia under 1800-talet?','Att människor flyttade från Sverige till andra länder','Emigration betyder utvandring.','Emigration betyder utvandring från ett land. Immigration betyder invandring till ett land. På 1800-talet utvandrade många svenskar.'),
('religion-25-p2','Vad kallas islams fastemånad?','Ramadan','Ramadan är fastemånaden.','Ramadan är en månad i den muslimska kalendern då många muslimer fastar från gryning till solnedgång. Det finns undantag från fastan.'),
('biology-repeatfix-g3-1','Vad visar en enkel näringskedja?','Hur energi förs vidare när organismer äter varandra','En näringskedja visar hur energi förs vidare mellan organismer.','En näringskedja visar hur energi förs vidare från en organism till nästa, till exempel gräs → hare → räv.'),
('bio6-v23-b6-q6','Vad är antibiotikaresistens?','När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade','Resistens gäller bakterier som inte längre påverkas tillräckligt av vissa antibiotika.','Antibiotika kan döda eller hämma känsliga bakterier. Resistenta bakterier påverkas mindre och kan överleva och föröka sig. Det är bakterierna, inte människan, som är resistenta.'),
('fysik-20-p3-r35','Vad anger strömstyrkan i en krets?','Hur mycket elektrisk laddning som passerar per sekund','Strömstyrka beskriver laddningsflöde och mäts i ampere.','Strömstyrka är hur mycket elektrisk laddning som passerar en punkt varje sekund. En ampere motsvarar en coulomb per sekund.'),
('kemi-8-p1-r36','Vad är en legering, till exempel brons?','Ett metalliskt material av minst två grundämnen','Legeringar kan kombineras för att få önskade materialegenskaper.','En legering är ett metalliskt material som innehåller minst två grundämnen, varav minst ett är en metall. Brons består vanligtvis huvudsakligen av koppar och tenn.'),
('samhällskunskap-1-p10','Vad bör den som leder klassrådet göra när två elever vill tala?','Ge båda möjlighet att tala i tur och ordning','Att lyssna på fler hjälper gruppen att förstå olika förslag.','När båda får tala i tur och ordning får klassrådet höra fler åsikter. Det gör mötet mer rättvist och hjälper gruppen att fatta genomtänkta beslut.'),
('fr-1-p4','Vad betyder ”Merci”?','Tack','Merci betyder tack.','Merci betyder tack på franska. Merci beaucoup betyder tack så mycket.'),
('de-1-p1','Vad betyder ”Hallo” på tyska?','Hej','Hallo betyder hej.','Hallo betyder hej på tyska och används som en vanlig hälsning. Guten Tag är en något mer formell hälsning.'),
('adult-matte-01-q01','Beräkna 17 + 3 × 6.','35','Multiplicera först: 3 × 6 = 18. Lägg sedan till 17.','Multiplikation går före addition: 3 × 6 = 18, sedan 17 + 18 = 35. Om additionen skulle göras först behövs parenteser.'),
('adult-logik-01-q01','Vilket tal fortsätter följden 5, 10, 15, 20 om skillnaden är konstant?','25','Varje steg ökar med 5. Nästa tal är 25.','Skillnaden mellan två följande tal är alltid 5. Därför fortsätter följden med 20 + 5 = 25.'),
('adult-geografi-01-q01-r472','Vilket land gränsar till både Spanien och Frankrike i Pyrenéerna?','Andorra','Andorra är en liten stat mellan Spanien och Frankrike.','Andorra ligger i bergskedjan Pyrenéerna mellan Frankrike och Spanien och har landgräns till båda länderna.'),
('adult-historia-02-q04-r472','Vilken medeltida union förenade Danmark, Norge och Sverige under en gemensam monark?','Kalmarunionen','Unionen upprättades 1397.','Kalmarunionen etablerades 1397 och förenade de tre nordiska kungarikena under en gemensam monark, även om deras lagar och institutioner inte blev identiska.'),
('adult-fysik-05-q02','Hur förändras hydrostatiskt tryck med djupet i en homogen vätska?','Ökar linjärt','Tryckskillnaden är ρgh.','Vätskans övertryck på djupet h är ρgh, där ρ är densitet och g tyngdacceleration. Vid konstant densitet ökar övertrycket linjärt med djupet.'),
('adult-fysik-05-q04','Vad mäter densitet?','Massa per volym','SI-enheten är kg/m³.','Densitet är massa per volym, ρ = m/V. SI-enheten är kg/m³; två lika stora föremål kan ha olika massa om deras densitet skiljer sig.'),
('adult-kemi-04-q01','Vad betecknar pH ungefär i en utspädd vattenlösning?','Negativa tiologaritmen av vätejonaktiviteten','Lägre pH betyder högre vätejonaktivitet.','pH definieras som minus tiologaritmen av vätejonaktiviteten. En sänkning med en pH-enhet innebär tio gånger högre vätejonaktivitet.'),
('adult-kemi-01-q01-r472','Vad anger atomnumret i periodiska systemet?','Protonantal','Protonantalet bestämmer grundämnet.','Atomnumret anger protonantalet i atomkärnan. Isotoper av samma grundämne har samma protonantal men olika antal neutroner.'),
('adult-biologi-02-q02','Vad är genotyp?','En individs genetiska sammansättning vid ett eller flera loci','Fenotypen påverkas ofta också av miljön.','Genotypen beskriver den genetiska sammansättningen, till exempel vilka alleler som finns vid ett visst locus. Fenotypen är observerbara egenskaper som kan påverkas av både genotyp och miljö.'),
('adult-biologi-05-q06','Vilken vävnad förbinder skelettmuskel med ben?','Sena','Senor överför muskelkraft.','Senor överför kraft från skelettmuskler till skelettet. Ledband förbinder i stället främst ben med ben och stabiliserar leder.'),
('adult-samhallskunskap-05-q01-a47','Vilken skillnad finns mellan Europeiska rådet och Europeiska unionens råd?','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar','Organen har olika deltagare och uppgifter även om namnen liknar varandra.','Europeiska rådet består bland annat av medlemsländernas stats- och regeringschefer och anger EU:s övergripande politiska riktning. Europeiska unionens råd samlar medlemsländernas ministrar och deltar bland annat i lagstiftningen.'),
('adult-allmanbildning-12-q08','Vad är ett skjutmått främst avsett för?','Mätning av bland annat yttre, inre och djupmått','Verktyget har käftar och ofta en djupmätare.','Skjutmåttet har yttre och inre mätkäftar samt ofta en djupmätare. Det används för att mäta exempelvis diameter, bredd och håldjup.'),
('adult-allmanbildning-01-q05','Vilken konstnär målade Nattvakten?','Rembrandt','Gruppporträttet målades 1642.','Nattvakten målades av Rembrandt 1642. Det är ett grupporträtt av ett nederländskt borgargarde från den nederländska guldåldern.'),
('adult-engelska-05-q08-r49','Choose the modal expressing obligation: We ___ finish before noon; it is a compulsory deadline.','must','Must expresses obligation.','Must expresses a strong obligation: the deadline is compulsory. May expresses permission or possibility, and might expresses possibility.'),
('svenska-25-p6','Vilket ord är ett räkneord?','sju','Sju anger antal.','Sju talar om hur många det finns, till exempel sju äpplen. Ord som anger antal eller ordning kallas räkneord.'),
('engelska-1-p3','What does “between” mean?','mellan','Between betyder mellan.','Between betyder mellan: The ball is between two chairs betyder att bollen är mellan två stolar.'),
('engelska-2-p8-r29','Which sentence describes a car that is moving slowly?','The car is slow.','Slow betyder långsam.','Slow beskriver något långsamt. The car is slow betyder att bilen är långsam. The car is fast betyder motsatsen.'),
('engelska-3-p2-r29','Which one is used for cutting paper?','scissors','Scissors betyder sax.','Scissors betyder sax. På engelska används oftast pluralformen: a pair of scissors är en sax.'),
('engelska-3-p7-r29','Read: “Eva has a little brown rabbit.” What animal does Eva have?','A rabbit','Rabbit betyder kanin.','I meningen är rabbit djuret, medan little och brown berättar hur det ser ut. Eva har alltså en liten brun kanin.'),
('engelska-3-p8-r29','Which sentence tells you the weather is windy?','It is windy.','Windy betyder blåsigt.','Wind betyder vind och windy beskriver att det blåser. It is windy betyder att det är blåsigt.'),
('engelska-5-p7-r29','Read the sign “OPEN”. What does it mean?','Öppet','Open betyder öppet.','OPEN på en skylt betyder att det är öppet. Motsatsen är CLOSED, alltså stängt.'),
('engelska-6-p2','Choose the correct word: “They ___ playing football.”','are','They använder are.','Med they använder du are: They are playing football, de spelar fotboll just nu. I använder am och he eller she använder is.'),
('engelska-6-p8-r29','Which word means “päron”?','pear','Pear betyder päron.','Pear är päron. Apple är äpple och peach är persika.'),
('engelska-9-p2','Which word means a group of people related to each other, such as parents and children?','family','Family betyder familj.','Family betyder familj, till exempel föräldrar och barn. Relatives betyder släktingar.'),
('engelska-9-p7-r29','Which word means “hundvalp”?','puppy','Puppy betyder hundvalp.','Puppy är en hundvalp. Kitten är en kattunge och dog betyder hund.'),
('engelska-9-p9-r29','What do you put on your feet before your shoes?','socks','Socks betyder strumpor.','Socks är strumpor. Du har dem på fötterna under skorna. Shoes betyder skor.'),
('engelska-9-p10-r29','The message says “See you on Sunday!” On which day will you meet?','Söndag','Sunday betyder söndag.','Sunday betyder söndag. See you on Sunday betyder vi ses på söndag.'),
('engelska-23-p6-r29','What does “I''m hungry” mean?','Jag är hungrig.','Hungry betyder hungrig.','I''m är kort för I am och hungry betyder hungrig. Hela meningen blir jag är hungrig.'),
('engelska-27-p3-r29','The shop sign says “EXIT”. What does it mean?','Utgång','Exit betyder utgång.','EXIT visar vägen ut ur en byggnad. ENTRANCE betyder ingång.'),
('engelska-27-p5','What does “careful” mean?','försiktig','Careful means försiktig.','Careful betyder försiktig eller noggrann. Be careful! betyder Var försiktig!'),
('engelska-27-p7-r29','Which word means “långsam”?','slow','Slow betyder långsam.','Slow betyder långsam. Fast betyder snabb. A slow train är ett långsamt tåg.'),
('engelska-27-p8-r29','What does “Turn left” mean?','Sväng vänster','Left betyder vänster.','Turn betyder sväng och left betyder vänster. Turn right är sväng höger.'),
('engelska-28-p6','Choose the connector: “I was tired, ___ I finished.”','but','But signals contrast.','But betyder men och visar en motsats: personen var trött men gjorde klart uppgiften ändå.'),
('engelska-28-p7-r29','Read: “Anna takes her umbrella when it rains.” What does she take?','An umbrella','Umbrella betyder paraply.','Umbrella är paraply. When it rains berättar när Anna tar det, alltså när det regnar.'),
('engelska-14-p7-r29','Which word fits: “My old bike is heavier; this new one is ___.”','lighter','Lighter betyder lättare.','Heavy betyder tung och heavier tyngre. Lighter betyder lättare och passar när den nya cykeln väger mindre.'),
('engelska-14-p10-r29','Which word completes: “The teacher explained it ___, so everyone understood.”','clearly','Clearly betyder tydligt.','Clearly betyder tydligt och beskriver hur läraren förklarade. Clear är adjektivet, clearly är adverbet.'),
('engelska-25-p4-r29','“The forecast says it will be foggy.” What may be difficult?','Seeing far ahead','Foggy betyder dimmigt.','Foggy betyder dimmigt. Små vattendroppar i luften gör att det blir svårare att se långt framför sig.'),
('engelska-16-p1','What does “reliable source” mean?','en pålitlig källa','Reliable betyder pålitlig.','Reliable betyder pålitlig och source betyder källa. En pålitlig källa ger uppgifter som går att lita på efter granskning.'),
('geografi-block-9-d3-r30','Hur kan träd och gräs bidra till att minska jorderosion?','Rötterna håller ihop jorden','Rötter stabiliserar marken.','Rötter binder jordpartiklarna och vegetation bromsar vatten och vind. Därför kan mindre jord föras bort.'),
('biologi-20-p4-r34','Varför kan en växt inte tillverka lika mycket socker genom fotosyntes i mörker?','Utan ljus saknas energikällan för processen','Fotosyntes behöver ljusenergi.','Fotosyntesen använder ljusenergi för att omvandla vatten och koldioxid till socker och syre. I mörker saknas energin för denna process.'),
('fr-1-p7','Vilket ord betyder ”ja” på franska?','Oui','Oui betyder ja.','Oui betyder ja. Om någon frågar Tu parles français ? (Talar du franska?) kan du svara Oui.'),
('fr-1-p8','Vad betyder ”Non”?','Nej','Non betyder nej.','Non betyder nej. Det är motsatsen till oui, som betyder ja.'),
('matte-32-p1','Hur mycket är 2 + 3?','5','Lägg ihop talen.','Börja på 2 och räkna 3 steg framåt. Då hamnar du på 5. Alltså är 2 + 3 = 5.'),
('matte-32-p2','Hur mycket är 3 + 5?','8','Lägg ihop talen.','Börja på 3 och räkna 5 steg framåt. Då hamnar du på 8. Alltså är 3 + 5 = 8.'),
('matte-32-p3','Hur mycket är 4 + 7?','11','Lägg ihop talen.','Dela 7 i 6 och 1. 4 + 6 blir 10. Lägg till 1 så får du 11.'),
('matte-32-p4','Hur mycket är 5 + 9?','14','Lägg ihop talen.','Dela 9 i 5 och 4. 5 + 5 blir 10. Lägg till 4 så får du 14.'),
('matte-32-p5','Hur mycket är 6 + 3?','9','Lägg ihop talen.','Börja på 6 och räkna 3 steg framåt. Då hamnar du på 9. Alltså är 6 + 3 = 9.'),
('matte-32-p6','Hur mycket är 7 + 5?','12','Lägg ihop talen.','Dela 5 i 3 och 2. 7 + 3 blir 10. Lägg till 2 så får du 12.'),
('matte-32-p7','Hur mycket är 8 + 7?','15','Lägg ihop talen.','Dela 7 i 2 och 5. 8 + 2 blir 10. Lägg till 5 så får du 15.'),
('matte-32-p8','Hur mycket är 9 + 9?','18','Lägg ihop talen.','Dela 9 i 1 och 8. 9 + 1 blir 10. Lägg till 8 så får du 18.'),
('matte-32-p9','Hur mycket är 10 + 3?','13','Lägg ihop talen.','Börja på 10 och räkna 3 steg framåt. Då hamnar du på 13. Alltså är 10 + 3 = 13.'),
('matte-32-p10','Hur mycket är 11 + 5?','16','Lägg ihop talen.','Börja på 11 och räkna 5 steg framåt. Då hamnar du på 16. Alltså är 11 + 5 = 16.'),
('matte-33-p1','Vad är 3 + 2?','5','Addera talen.','Börja på 3 och räkna 2 steg framåt. Då hamnar du på 5. Alltså är 3 + 2 = 5.'),
('matte-g5-mirror-17-p-1','Hur mycket är 2 + 3?','5','Lägg ihop talen.','Börja på 2 och räkna 3 steg framåt. Då hamnar du på 5. Alltså är 2 + 3 = 5.'),
('matte-g5-mirror-17-p-2','Hur mycket är 3 + 5?','8','Lägg ihop talen.','Börja på 3 och räkna 5 steg framåt. Då hamnar du på 8. Alltså är 3 + 5 = 8.'),
('matte-g5-mirror-17-p-3','Hur mycket är 4 + 7?','11','Lägg ihop talen.','Dela 7 i 6 och 1. 4 + 6 blir 10. Lägg till 1 så får du 11.'),
('matte-g5-mirror-17-p-4','Hur mycket är 5 + 9?','14','Lägg ihop talen.','Dela 9 i 5 och 4. 5 + 5 blir 10. Lägg till 4 så får du 14.'),
('matte-g5-mirror-17-p-5','Hur mycket är 6 + 3?','9','Lägg ihop talen.','Börja på 6 och räkna 3 steg framåt. Då hamnar du på 9. Alltså är 6 + 3 = 9.'),
('matte-g5-mirror-17-p-6','Hur mycket är 7 + 5?','12','Lägg ihop talen.','Dela 5 i 3 och 2. 7 + 3 blir 10. Lägg till 2 så får du 12.'),
('matte-g5-mirror-17-p-7','Hur mycket är 8 + 7?','15','Lägg ihop talen.','Dela 7 i 2 och 5. 8 + 2 blir 10. Lägg till 5 så får du 15.'),
('matte-g5-mirror-17-p-8','Hur mycket är 9 + 9?','18','Lägg ihop talen.','Dela 9 i 1 och 8. 9 + 1 blir 10. Lägg till 8 så får du 18.'),
('matte-g5-mirror-17-p-9','Hur mycket är 10 + 3?','13','Lägg ihop talen.','Börja på 10 och räkna 3 steg framåt. Då hamnar du på 13. Alltså är 10 + 3 = 13.'),
('matte-g5-mirror-17-p-10','Hur mycket är 11 + 5?','16','Lägg ihop talen.','Börja på 11 och räkna 5 steg framåt. Då hamnar du på 16. Alltså är 11 + 5 = 16.'),
('matte-g5-mirror-18-p-1','Vad är 3 + 2?','5','Addera talen.','Börja på 3 och räkna 2 steg framåt. Då hamnar du på 5. Alltså är 3 + 2 = 5.'),
('de-3-p10','Vad betyder ”zehn”?','Tio','Zehn betyder tio.','Zehn är talet 10. Repetera talföljden: neun (9), zehn (10), elf (11).'),
('de-3-p2','Vad betyder ”zwei”?','Två','Zwei betyder två.','Zwei är talet 2. Repetera talföljden: eins (1), zwei (2), drei (3).'),
('de-3-p3','Vilket tal betyder ”drei”?','Tre','Drei betyder tre.','Drei är talet 3. Repetera talföljden: zwei (2), drei (3), vier (4).'),
('de-3-p4','Vad betyder ”vier”?','Fyra','Vier betyder fyra.','Vier är talet 4. Repetera talföljden: drei (3), vier (4), fünf (5).'),
('de-3-p5','Vilket tal är ”fünf”?','Fem','Fünf betyder fem.','Fünf är talet 5. Repetera talföljden: vier (4), fünf (5), sechs (6).'),
('de-3-p6','Vad betyder ”sechs”?','Sex','Sechs betyder sex.','Sechs är talet 6. Repetera talföljden: fünf (5), sechs (6), sieben (7).'),
('de-3-p7','Vilket tal betyder ”sieben”?','Sju','Sieben betyder sju.','Sieben är talet 7. Repetera talföljden: sechs (6), sieben (7), acht (8).'),
('de-3-p8','Vad betyder ”acht”?','Åtta','Acht betyder åtta.','Acht är talet 8. Repetera talföljden: sieben (7), acht (8), neun (9).'),
('de-3-p9','Vilket tal är ”neun”?','Nio','Neun betyder nio.','Neun är talet 9. Repetera talföljden: acht (8), neun (9), zehn (10).'),
('fr-10-p2','Vad betyder ”mardi”?','Tisdag','Mardi betyder tisdag.','Mardi är tisdag, dagen efter lundi (måndag) och före mercredi (onsdag).'),
('fr-10-p3','Vilken dag är ”mercredi”?','Onsdag','Mercredi betyder onsdag.','Mercredi är onsdag. Den kommer efter mardi (tisdag) och före jeudi (torsdag).'),
('fr-10-p4','Vad betyder ”jeudi”?','Torsdag','Jeudi betyder torsdag.','Jeudi är torsdag, mellan mercredi (onsdag) och vendredi (fredag).'),
('fr-10-p5','Vilken veckodag är ”vendredi”?','Fredag','Vendredi betyder fredag.','Vendredi är fredag, dagen före samedi (lördag). På franska skrivs veckodagar normalt med liten bokstav.'),
('fr-10-p6','Vad betyder ”samedi”?','Lördag','Samedi betyder lördag.','Samedi är lördag. Helgen heter le week-end och omfattar samedi och dimanche.'),
('fr-10-p7','Vilken dag betyder ”dimanche”?','Söndag','Dimanche betyder söndag.','Dimanche är söndag, dagen efter samedi (lördag) och före lundi (måndag).'),
('fr-10-p8','Vad betyder ”aujourd''hui”?','Idag','Aujourd''hui betyder idag.','Aujourd''hui betyder idag. Aujourd''hui, il fait beau betyder Idag är det fint väder.'),
('fr-3-p10','Vilket tal betyder ”dix”?','Tio','Dix betyder tio.','Dix är talet 10. Repetera talföljden: neuf (9), dix (10), onze (11).'),
('fr-3-p2','Vilket tal betyder ”deux”?','Två','Deux betyder två.','Deux är talet 2. Repetera talföljden: un (1), deux (2), trois (3).'),
('fr-3-p3','Vad betyder ”trois”?','Tre','Trois betyder tre.','Trois är talet 3. Repetera talföljden: deux (2), trois (3), quatre (4).'),
('fr-3-p4','Vilket franskt ord betyder fyra?','Quatre','Quatre betyder fyra.','Quatre är talet 4. Repetera talföljden: trois (3), quatre (4), cinq (5).'),
('fr-3-p5','Vad betyder ”cinq”?','Fem','Cinq betyder fem.','Cinq är talet 5. Repetera talföljden: quatre (4), cinq (5), six (6).'),
('fr-3-p6','Vilket tal är ”six”?','Sex','Six betyder sex.','Six är talet 6. Repetera talföljden: cinq (5), six (6), sept (7).'),
('fr-3-p7','Vad betyder ”sept”?','Sju','Sept betyder sju.','Sept är talet 7. Repetera talföljden: six (6), sept (7), huit (8).'),
('fr-3-p8','Vilket franskt ord betyder åtta?','Huit','Huit betyder åtta.','Huit är talet 8. Repetera talföljden: sept (7), huit (8), neuf (9).'),
('fr-4-p1','Vilken färg betyder ”rouge”?','Röd','Rouge betyder röd.','Rouge betyder röd. Une pomme rouge är ett rött äpple; ordet rouge har samma form här oavsett genus.'),
('fr-4-p4','Vad betyder ”jaune”?','Gul','Jaune betyder gul.','Jaune betyder gul. Un citron jaune är en gul citron. Adjektivet står här efter substantivet.'),
('fr-6-p10','Vad betyder verbet ”lire”?','Läsa','Lire betyder läsa.','Lire betyder läsa. Je lis un livre betyder Jag läser en bok; lis är formen med je.'),
('fr-6-p9','Vad betyder verbet ”écouter”?','Lyssna','Écouter betyder lyssna.','Écouter betyder lyssna på. J''écoute de la musique betyder Jag lyssnar på musik.'),
('franska-extra-223-1-4-0','Vad betyder ”Bienvenue”?','Välkommen','Bienvenue betyder välkommen.','Bienvenue betyder välkommen. Du kan säga Bienvenue à Paris!, alltså Välkommen till Paris!'),
('franska-extra-223-3-1-0','Vad betyder ”seize”?','sexton','seize betyder sexton.','Seize är talet 16. Repetera talföljden: quinze (15), seize (16), dix-sept (17).'),
('franska-extra-223-3-1-1-r46','Hur skrivs talet 11 på franska?','onze','Onze är elva.','Onze är talet 11. Repetera talföljden: dix (10), onze (11), douze (12).'),
('franska-extra-223-3-2-0','Vad betyder ”dix-sept”?','sjutton','dix-sept betyder sjutton.','Dix-sept är talet 17. Repetera talföljden: seize (16), dix-sept (17), dix-huit (18). Här bildas talet med dix (10) och sept (7).'),
('franska-extra-223-3-2-1-r46','Vilket franskt tal är 12?','douze','Douze är tolv.','Douze är talet 12. Repetera talföljden: onze (11), douze (12), treize (13).'),
('franska-extra-223-3-3-0','Vad betyder ”dix-huit”?','arton','dix-huit betyder arton.','Dix-huit är talet 18. Repetera talföljden: dix-sept (17), dix-huit (18), dix-neuf (19). Här bildas talet med dix (10) och huit (8).'),
('franska-extra-223-3-3-1-r46','Vad betyder ”treize”?','Tretton','Treize är tretton.','Treize är talet 13. Repetera talföljden: douze (12), treize (13), quatorze (14).'),
('franska-extra-223-3-4-0','Vad betyder ”dix-neuf”?','nitton','dix-neuf betyder nitton.','Dix-neuf är talet 19. Repetera talföljden: dix-huit (18), dix-neuf (19), vingt (20). Här bildas talet med dix (10) och neuf (9).'),
('franska-extra-223-3-4-1-r46','Du ser priset 14 euro. Vilket är talet på franska?','quatorze','Quatorze betyder fjorton.','Quatorze är talet 14. Repetera talföljden: treize (13), quatorze (14), quinze (15).'),
('franska-extra-223-3-5-0','Vad betyder ”vingt”?','tjugo','vingt betyder tjugo.','Vingt är talet 20. Repetera talföljden: dix-neuf (19), vingt (20), vingt-et-un (21).'),
('franska-extra-223-3-5-1-r46','Hur skrivs talet 15 på franska?','quinze','Quinze betyder femton.','Quinze är talet 15. Repetera talföljden: quatorze (14), quinze (15), seize (16).'),
('tyska-extra-223-3-1-0','Vad betyder ”sechzehn”?','sexton','sechzehn betyder sexton.','Sechzehn är talet 16. Repetera talföljden: fünfzehn (15), sechzehn (16), siebzehn (17). Observera den förkortade stammen före -zehn.'),
('tyska-extra-223-3-1-1-r46','Hur skrivs talet 11 på tyska?','elf','Elf är elva.','Elf är talet 11. Repetera talföljden: zehn (10), elf (11), zwölf (12).'),
('tyska-extra-223-3-2-0','Vad betyder ”siebzehn”?','sjutton','siebzehn betyder sjutton.','Siebzehn är talet 17. Repetera talföljden: sechzehn (16), siebzehn (17), achtzehn (18). Observera den förkortade stammen före -zehn.'),
('tyska-extra-223-3-2-1-r46','Vilket tyskt tal är 12?','zwölf','Zwölf betyder tolv.','Zwölf är talet 12. Repetera talföljden: elf (11), zwölf (12), dreizehn (13).'),
('tyska-extra-223-3-3-0','Vad betyder ”achtzehn”?','arton','achtzehn betyder arton.','Achtzehn är talet 18. Repetera talföljden: siebzehn (17), achtzehn (18), neunzehn (19). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-3-1-r46','Vad betyder ”dreizehn”?','Tretton','Dreizehn betyder tretton.','Dreizehn är talet 13. Repetera talföljden: zwölf (12), dreizehn (13), vierzehn (14). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-4-0','Vad betyder ”neunzehn”?','nitton','neunzehn betyder nitton.','Neunzehn är talet 19. Repetera talföljden: achtzehn (18), neunzehn (19), zwanzig (20). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-4-1-r46','Du ser priset 14 euro. Vilket är talet på tyska?','vierzehn','Vierzehn är fjorton.','Vierzehn är talet 14. Repetera talföljden: dreizehn (13), vierzehn (14), fünfzehn (15). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-5-0','Vad betyder ”zwanzig”?','tjugo','zwanzig betyder tjugo.','Zwanzig är talet 20. Repetera talföljden: neunzehn (19), zwanzig (20), einundzwanzig (21).'),
('tyska-extra-223-3-5-1-r46','Hur skrivs talet 15 på tyska?','fünfzehn','Fünfzehn betyder femton.','Fünfzehn är talet 15. Repetera talföljden: vierzehn (14), fünfzehn (15), sechzehn (16). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('de-1-p7','Vad betyder ”Danke”?','Tack','Danke betyder tack.','Danke betyder tack. Du kan svara Danke schön när någon hjälper dig; Bitte kan betyda varsågod.'),
('de-10-p10','Vad betyder ”gestern”?','Igår','Gestern betyder igår.','Gestern betyder igår. Gestern war ich zu Hause betyder Igår var jag hemma.'),
('de-10-p2','Vad betyder ”Dienstag”?','Tisdag','Dienstag betyder tisdag.','Dienstag är tisdag, dagen efter Montag (måndag) och före Mittwoch (onsdag).'),
('de-10-p3','Vilken dag är ”Mittwoch”?','Onsdag','Mittwoch betyder onsdag.','Mittwoch är onsdag. Mitt och Woche hör ihop med veckans mitt.'),
('de-10-p4','Vad betyder ”Donnerstag”?','Torsdag','Donnerstag betyder torsdag.','Donnerstag är torsdag, mellan Mittwoch (onsdag) och Freitag (fredag).'),
('de-10-p5','Vilken veckodag är ”Freitag”?','Fredag','Freitag betyder fredag.','Freitag är fredag, dagen före Samstag (lördag). Veckodagar skrivs med stor bokstav på tyska.'),
('de-10-p6','Vad betyder ”Samstag”?','Lördag','Samstag betyder lördag.','Samstag är lördag. Das Wochenende omfattar Samstag och Sonntag.'),
('de-10-p7','Vilken dag betyder ”Sonntag”?','Söndag','Sonntag betyder söndag.','Sonntag är söndag, dagen efter Samstag (lördag) och före Montag (måndag).'),
('de-10-p8','Vad betyder ”heute”?','Idag','Heute betyder idag.','Heute betyder idag. Heute ist Montag betyder Idag är det måndag.'),
('de-11-p10','Vad betyder ”aber”?','Men','Aber betyder men.','Aber betyder men och binder ihop motsatser: Ich bin müde, aber ich lerne (Jag är trött, men jag lär mig).'),
('de-12-p2','Vad betyder ”auf”?','På','Auf betyder på.','Auf betyder på, som i Das Buch liegt auf dem Tisch: Boken ligger på bordet.'),
('de-12-p3','Vad betyder ”unter”?','Under','Unter betyder under.','Unter betyder under. Die Katze ist unter dem Tisch betyder Katten är under bordet.'),
('de-12-p5','Vad betyder ”hinter”?','Bakom','Hinter betyder bakom.','Hinter betyder bakom. Hinter dem Haus betyder bakom huset.'),
('de-12-p6','Vad betyder ”neben”?','Bredvid','Neben betyder bredvid.','Neben betyder bredvid. Neben der Tür betyder bredvid dörren.'),
('de-12-p7','Vad betyder ”zwischen”?','Mellan','Zwischen betyder mellan.','Zwischen betyder mellan. Zwischen zwei Häusern betyder mellan två hus.'),
('de-4-p1','Vilken färg betyder ”rot”?','Röd','Rot betyder röd.','Rot betyder röd. Die Tomate ist rot betyder Tomaten är röd.'),
('de-4-p10','Vad betyder ”grau”?','Grå','Grau betyder grå.','Grau betyder grå. Der Himmel ist grau betyder Himlen är grå.'),
('de-4-p2','Vad betyder ”blau”?','Blå','Blau betyder blå.','Blau betyder blå. Der Himmel ist blau betyder Himlen är blå.'),
('de-4-p3','Vilken färg är ”grün”?','Grön','Grün betyder grön.','Grün betyder grön. Das Gras ist grün betyder Gräset är grönt. Lägg märke till ü.'),
('de-4-p4','Vad betyder ”gelb”?','Gul','Gelb betyder gul.','Gelb betyder gul. Die Banane ist gelb betyder Bananen är gul.'),
('de-4-p5','Vilken färg betyder ”schwarz”?','Svart','Schwarz betyder svart.','Schwarz betyder svart. Die Katze ist schwarz betyder Katten är svart.'),
('de-4-p6','Vad betyder ”weiß”?','Vit','Weiß betyder vit.','Weiß betyder vit. Der Schnee ist weiß betyder Snön är vit. Lägg märke till bokstaven ß.'),
('de-6-p10','Vad betyder verbet ”schreiben”?','Skriva','Schreiben betyder skriva.','Schreiben betyder skriva. Ich schreibe einen Brief betyder Jag skriver ett brev.'),
('de-6-p9','Vad betyder verbet ”lesen”?','Läsa','Lesen betyder läsa.','Lesen betyder läsa. Ich lese ein Buch betyder Jag läser en bok; lese är formen med ich.'),
('fr-10-p10','Vad betyder ”hier”?','Igår','Hier betyder igår.','Hier betyder igår. Hier, j''étais à l''école betyder Igår var jag i skolan.'),
('fr-10-p9','Vad betyder ”demain” som tidsord?','Imorgon','Demain betyder imorgon.','Demain betyder imorgon. À demain! betyder Vi ses imorgon!'),
('fr-11-p10','Vad betyder ”mais”?','Men','Mais betyder men.','Mais betyder men och binder ihop två tankar som kontrasterar: Je suis fatigué, mais je travaille (Jag är trött, men jag arbetar).'),
('fr-12-p2','Vad betyder ”sur”?','På','Sur betyder på.','Sur betyder på, till exempel Le livre est sur la table: Boken ligger på bordet.'),
('fr-12-p3','Vad betyder ”sous”?','Under','Sous betyder under.','Sous betyder under. Le chat est sous la chaise betyder Katten är under stolen.'),
('fr-12-p4','Vad betyder ”devant”?','Framför','Devant betyder framför.','Devant betyder framför. Je suis devant la maison betyder Jag är framför huset.'),
('fr-12-p5','Vad betyder ”derrière”?','Bakom','Derrière betyder bakom.','Derrière betyder bakom. Le chien est derrière la porte betyder Hunden är bakom dörren.'),
('fr-12-p7','Vad betyder ”entre”?','Mellan','Entre betyder mellan.','Entre betyder mellan. Entre deux maisons betyder mellan två hus.'),
('franska-extra-223-12-2-1-r46','Vad betyder ”Le chat est sous la table”?','Katten är under bordet','Sous betyder under.','Le chat är katten, est är är, sous betyder under och la table är bordet. Hela meningen blir Katten är under bordet.'),
('tyska-extra-223-12-1-0','Vad betyder ”oberhalb”?','ovanför','oberhalb betyder ovanför.','Oberhalb betyder ovanför, till exempel oberhalb der Stadt: ovanför staden. Motsatsen är unterhalb.'),
('tyska-extra-223-12-2-0','Vad betyder ”unterhalb”?','nedanför','unterhalb betyder nedanför.','Unterhalb betyder nedanför, till exempel unterhalb der Brücke: nedanför bron. Motsatsen är oberhalb.'),
('tyska-extra-223-12-5-0','Vad betyder ”gegenüber”?','mittemot','gegenüber betyder mittemot.','Gegenüber betyder mittemot. Gegenüber dem Bahnhof betyder mittemot stationen.'),
('tyska-extra-223-4-3-0','Vad betyder ”braun”?','brun','braun betyder brun.','Braun betyder brun. Der Hund ist braun betyder Hunden är brun.'),
('tyska-extra-223-9-1-1-r46','Vad betyder ”das Badezimmer”?','Badrummet','Badezimmer betyder badrum.','Das Badezimmer är badrummet. Bad betyder bad och Zimmer betyder rum. Tyska substantiv skrivs med stor bokstav.'),
('tyska-extra-223-9-2-1-r46','Hur säger man ”vardagsrummet” på tyska?','das Wohnzimmer','Wohnzimmer betyder vardagsrum.','Das Wohnzimmer betyder vardagsrummet. Zimmer betyder rum och wohnen betyder bo. Kom ihåg artikeln das.'),
('adult-allmanbildning-04-q10','Vem lade fram en modell med naturligt urval i Om arternas uppkomst?','Charles Darwin','Boken publicerades 1859.','Darwin beskrev naturligt urval i Om arternas uppkomst (1859). Ärftliga variationer som gynnar överlevnad och fortplantning kan bli vanligare över generationer.'),
('adult-allmanbildning-06-q07-r472','Vad är allitteration?','Upprepning av inledande ljud','Exempelvis ”vinden viner”.','Allitteration innebär att närliggande ord börjar med samma eller liknande ljud, som vinden viner. Det skiljer sig från slutrim, där ordens slutljud liknar varandra.'),
('adult-allmanbildning-08-q08','Vad är en krypterad datas huvudsakliga egenskap?','Innehållet görs oläsbart utan lämplig nyckel','Kryptering skyddar konfidentialitet.','Kryptering omvandlar läsbar klartext till chiffertext med hjälp av en algoritm och nyckel. En behörig mottagare med rätt nyckel kan återställa innehållet.'),
('adult-allmanbildning-10-q01','Vad är amortering?','Återbetalning av kapitalbelopp','Amortering minskar skulden.','Amortering är återbetalning av själva lånebeloppet, till skillnad från ränta som är kostnaden för lånet. Om du amorterar 1 000 kr minskar skulden med 1 000 kr.'),
('adult-allmanbildning-10-q05','Vad är en resultaträkning?','Sammanställning av intäkter och kostnader under en period','Skillnaden ger resultatet.','Resultaträkningen visar intäkter och kostnader under en period och hur skillnaden ger vinst eller förlust. Balansräkningen visar däremot tillgångar, skulder och eget kapital vid en viss tidpunkt.'),
('adult-allmanbildning-11-q06-r472','Vilken institution delar ut Nobelpriset i litteratur?','Svenska Akademien','Akademien utser litteraturpristagaren.','Svenska Akademien utser Nobelpristagaren i litteratur. Det är en annan prisutdelande institution än Kungliga Vetenskapsakademien, som utser pristagare i fysik och kemi.'),
('adult-allmanbildning-11-q10-r472','Vilken svensk arkitekt är känd för Stockholms stadshus?','Ragnar Östberg','Stadshuset invigdes 1923.','Ragnar Östberg var ansvarig arkitekt för Stockholms stadshus, som invigdes 1923. Byggnadens torn och läge vid vattnet är utmärkande delar av hans förslag.'),
('adult-allmanbildning-12-q05','Vad innebär härdning av stål i metallurgisk mening?','Värmebehandling som kan höja hårdheten genom förändrad mikrostruktur','Processen påverkar materialegenskaperna.','Vid konventionell härdning av lämpliga stål värms materialet och kyls så att mikrostrukturen förändras, ofta till hård martensit. Efterföljande anlöpning kan förbättra segheten.'),
('adult-biologi-06-q09-r472','Vilken grupp av mikroorganismer omfattar jäst och mögel?','Svampar','Svampar är eukaryoter.','Jäst och mögel hör till svampriket och har celler med cellkärna. Jäst är oftast encellig, medan mögelsvampar vanligen växer som trådar, hyfer.'),
('adult-engelska-11-q02','Choose: The woman ___ car was damaged contacted the company.','whose','Whose expresses possession.','Whose är den relativa formen som anger ägande: the woman whose car was damaged, kvinnan vars bil skadades. Who syftar på personen, medan which normalt syftar på en sak.'),
('adult-kemi-04-q06-a50','Vad händer normalt med pH när en stark syra späds med vatten?','Det stiger mot neutralt pH','Utspädning minskar oxoniumjonkoncentrationen.','När en stark syra späds minskar normalt oxoniumjonernas koncentration. Eftersom pH är den negativa logaritmen av vätejonaktiviteten stiger pH mot det neutrala värdet.'),
('adult-kemi-05-q01','Vad innebär oxidation i modern elektrokemi?','Avgivande av elektroner','Oxidationstalet ökar.','Vid oxidation avges elektroner och oxidationstalet ökar. Exempel: Zn → Zn²⁺ + 2e⁻. Elektronerna kan tas upp av ett annat ämne som då reduceras.'),
('adult-kemi-05-q02','Vad innebär reduktion?','Upptagande av elektroner','Oxidationstalet minskar.','Vid reduktion tas elektroner upp och oxidationstalet minskar. Exempel: Cu²⁺ + 2e⁻ → Cu. En oxidation och en reduktion sker tillsammans i en redoxreaktion.'),
('adult-kemi-05-q05','Vad är en elektrolyt?','Medium med rörliga joner','Joner transporterar laddning.','En elektrolyt innehåller rörliga joner som kan transportera elektrisk laddning, till exempel en saltlösning. Elektronerna transporteras däremot i den yttre metalliska ledaren.'),
('adult-kemi-06-q02-r472','Vilken funktionell grupp innefattar karboxylsyror?','Karboxylgrupp','Gruppen skrivs COOH.','Karboxylgruppen skrivs –COOH och består av en karbonylgrupp och en hydroxylgrupp på samma kolatom. Den kan avge en proton och bilda en karboxylatjon.'),
('mil-252-engelska-4-03','Vilket ordval är korrekt: ”The evidence is ___ to establish causation.”?','insufficient','Insufficient betyder otillräcklig.','Insufficient betyder otillräcklig. Meningen säger att bevisningen inte räcker för att fastställa orsakssamband. Sufficient skulle betyda att den räcker.'),
('mil-252-fysik-5-03','En fotons våglängd halveras i vakuum. Hur ändras fotonens rörelsemängd?','Den fördubblas','p = h/λ.','Fotonens rörelsemängd är p = h/λ, där h är Plancks konstant och λ våglängden. När λ halveras fördubblas kvoten och därmed rörelsemängden.'),
('mil-253-engelska-4-02','Vilket ord är närmast motsatsen till ”meticulous”?','Careless','Careless betyder vårdslös.','Meticulous betyder mycket noggrann, medan careless betyder slarvig eller vårdslös. Orden beskriver motsatta sätt att utföra en uppgift.'),
('mil-253-fysik-3-04','Vad händer med vattnets tryck vid botten av en behållare om vattenhöjden fördubblas men ytans övertryck är noll?','Övertrycket fördubblas','p = ρgh.','Det hydrostatiska övertrycket är ρgh, där ρ är densiteten, g tyngdaccelerationen och h vattendjupet. Om densiteten och g är konstanta ger dubblerad höjd dubbelt övertryck.'),
('mil-253-logik-4-04','En mängd S har 4 olika element. Hur många delmängder innehåller exakt två element?','6','C(4,2) = 6.','Du kan välja det första elementet på fyra sätt och det andra på tre sätt. Varje oordnat par räknas två gånger, så 4 × 3 / 2 = 6.'),
('mil-253-matte-3-04','En cylinder har dubbelt så stor radie men halva höjden som en annan. Hur förhåller sig volymerna?','Den första har dubbla volymen','π(2r)²(h/2) = 2πr²h.','Cylinderns volym är πr²h. Dubblerad radie ger fyra gånger basarean, medan halverad höjd ger faktorn 1/2. Totalt 4 × 1/2 = 2 gånger volymen.'),
('mil-255-historia-4-02','Vilket av följande årtal förknippas med den amerikanska självständighetsförklaringen?','1776','Självständighetsförklaringen antogs 1776.','Självständighetsförklaringen antogs 1776 och förklarade de tretton koloniernas självständighet från Storbritannien. USA:s konstitution tillkom senare, 1787.')
)
update aa_league.duel_catalog c set explanation=e.new_explanation
from edits e where c.source_id=e.id and c.prompt=e.prompt and c.answer=e.answer and c.explanation=e.old_explanation;
with edits(id,prompt,answer,old_explanation,new_explanation) as (values
('matte-22-p3','Vad är 7 + 8?','15','Addera talen.','7 + 8 = 15. Dela 8 i 3 och 5: 7 + 3 blir 10 och ytterligare 5 blir 15.'),
('matte-23-p2','Vad är 6% av 2?','0.12','Procent betyder hundradelar.','Sex procent är 6 av 100, alltså 0,06. Multiplicera 2 med 0,06: 0,12.'),
('matte-g5-mirror-15-p-2','Vad är 6% av 2?','0.12','Procent betyder hundradelar.','Sex procent är 6 av 100, alltså 0,06. Multiplicera 2 med 0,06: 0,12.'),
('svenska-3-p1','Vilket ord är stavat rätt?','stjärna','Ordet stavas stjärna.','Stjärna skrivs med stj, trots att de tre bokstäverna tillsammans bildar ett sj-ljud. Jämför med stjäla.'),
('svenska-15-p4-r28','Du vill övertyga skolan om att införa en läshörna. Vilket argument ger bäst stöd åt förslaget?','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.','Argumentet kopplar förslaget till en konkret möjlig nytta.','Ett argument förklarar varför förslaget är bra. Här kopplas läshörnan till bättre koncentration, vilket kan hjälpa elever att läsa.'),
('engelska-1-p2','What does “behind” mean?','bakom','Behind betyder bakom.','Behind betyder bakom. Till exempel: The cat is behind the chair = Katten är bakom stolen.'),
('engelska-24-p7-r29','Which reply best answers “Why are you learning English?”','Because I want to talk to people in other countries.','Why frågar varför; because inleder ett skäl.','Why frågar efter orsaken. Because betyder eftersom och inleder därför ett svar som förklarar varför man lär sig engelska.'),
('geografi-24-p6-v30','Vilken världsdel ligger på jordens allra sydligaste del?','Antarktis','Antarktis omger Sydpolen.','Antarktis ligger runt Sydpolen och är en världsdel. Arktis ligger runt Nordpolen och består till stor del av hav.'),
('geografi-6-p1','Vad betyder ett samhälles sårbarhet inför en naturfara?','Hur lätt samhället kan drabbas och hur svårt det är att hantera följderna','Sårbarhet påverkas bland annat av byggnader, beredskap, ekonomi och människors möjligheter.','Sårbarhet handlar om hur känsligt ett samhälle är när en fara inträffar. Till exempel kan ett område med dåligt byggnadsskydd och liten möjlighet till hjälp få större skador av samma storm.'),
('historia-14-p1-r31','Vad betyder emigration i svensk historia under 1800-talet?','Att människor flyttade från Sverige till andra länder','Emigration betyder utvandring.','Emigration betyder utvandring från ett land. Immigration betyder invandring till ett land. På 1800-talet utvandrade många svenskar.'),
('religion-25-p2','Vad kallas islams fastemånad?','Ramadan','Ramadan är fastemånaden.','Ramadan är en månad i den muslimska kalendern då många muslimer fastar från gryning till solnedgång. Det finns undantag från fastan.'),
('biology-repeatfix-g3-1','Vad visar en enkel näringskedja?','Hur energi förs vidare när organismer äter varandra','En näringskedja visar hur energi förs vidare mellan organismer.','En näringskedja visar hur energi förs vidare från en organism till nästa, till exempel gräs → hare → räv.'),
('bio6-v23-b6-q6','Vad är antibiotikaresistens?','När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade','Resistens gäller bakterier som inte längre påverkas tillräckligt av vissa antibiotika.','Antibiotika kan döda eller hämma känsliga bakterier. Resistenta bakterier påverkas mindre och kan överleva och föröka sig. Det är bakterierna, inte människan, som är resistenta.'),
('fysik-20-p3-r35','Vad anger strömstyrkan i en krets?','Hur mycket elektrisk laddning som passerar per sekund','Strömstyrka beskriver laddningsflöde och mäts i ampere.','Strömstyrka är hur mycket elektrisk laddning som passerar en punkt varje sekund. En ampere motsvarar en coulomb per sekund.'),
('kemi-8-p1-r36','Vad är en legering, till exempel brons?','Ett metalliskt material av minst två grundämnen','Legeringar kan kombineras för att få önskade materialegenskaper.','En legering är ett metalliskt material som innehåller minst två grundämnen, varav minst ett är en metall. Brons består vanligtvis huvudsakligen av koppar och tenn.'),
('samhällskunskap-1-p10','Vad bör den som leder klassrådet göra när två elever vill tala?','Ge båda möjlighet att tala i tur och ordning','Att lyssna på fler hjälper gruppen att förstå olika förslag.','När båda får tala i tur och ordning får klassrådet höra fler åsikter. Det gör mötet mer rättvist och hjälper gruppen att fatta genomtänkta beslut.'),
('fr-1-p4','Vad betyder ”Merci”?','Tack','Merci betyder tack.','Merci betyder tack på franska. Merci beaucoup betyder tack så mycket.'),
('de-1-p1','Vad betyder ”Hallo” på tyska?','Hej','Hallo betyder hej.','Hallo betyder hej på tyska och används som en vanlig hälsning. Guten Tag är en något mer formell hälsning.'),
('adult-matte-01-q01','Beräkna 17 + 3 × 6.','35','Multiplicera först: 3 × 6 = 18. Lägg sedan till 17.','Multiplikation går före addition: 3 × 6 = 18, sedan 17 + 18 = 35. Om additionen skulle göras först behövs parenteser.'),
('adult-logik-01-q01','Vilket tal fortsätter följden 5, 10, 15, 20 om skillnaden är konstant?','25','Varje steg ökar med 5. Nästa tal är 25.','Skillnaden mellan två följande tal är alltid 5. Därför fortsätter följden med 20 + 5 = 25.'),
('adult-geografi-01-q01-r472','Vilket land gränsar till både Spanien och Frankrike i Pyrenéerna?','Andorra','Andorra är en liten stat mellan Spanien och Frankrike.','Andorra ligger i bergskedjan Pyrenéerna mellan Frankrike och Spanien och har landgräns till båda länderna.'),
('adult-historia-02-q04-r472','Vilken medeltida union förenade Danmark, Norge och Sverige under en gemensam monark?','Kalmarunionen','Unionen upprättades 1397.','Kalmarunionen etablerades 1397 och förenade de tre nordiska kungarikena under en gemensam monark, även om deras lagar och institutioner inte blev identiska.'),
('adult-fysik-05-q02','Hur förändras hydrostatiskt tryck med djupet i en homogen vätska?','Ökar linjärt','Tryckskillnaden är ρgh.','Vätskans övertryck på djupet h är ρgh, där ρ är densitet och g tyngdacceleration. Vid konstant densitet ökar övertrycket linjärt med djupet.'),
('adult-fysik-05-q04','Vad mäter densitet?','Massa per volym','SI-enheten är kg/m³.','Densitet är massa per volym, ρ = m/V. SI-enheten är kg/m³; två lika stora föremål kan ha olika massa om deras densitet skiljer sig.'),
('adult-kemi-04-q01','Vad betecknar pH ungefär i en utspädd vattenlösning?','Negativa tiologaritmen av vätejonaktiviteten','Lägre pH betyder högre vätejonaktivitet.','pH definieras som minus tiologaritmen av vätejonaktiviteten. En sänkning med en pH-enhet innebär tio gånger högre vätejonaktivitet.'),
('adult-kemi-01-q01-r472','Vad anger atomnumret i periodiska systemet?','Protonantal','Protonantalet bestämmer grundämnet.','Atomnumret anger protonantalet i atomkärnan. Isotoper av samma grundämne har samma protonantal men olika antal neutroner.'),
('adult-biologi-02-q02','Vad är genotyp?','En individs genetiska sammansättning vid ett eller flera loci','Fenotypen påverkas ofta också av miljön.','Genotypen beskriver den genetiska sammansättningen, till exempel vilka alleler som finns vid ett visst locus. Fenotypen är observerbara egenskaper som kan påverkas av både genotyp och miljö.'),
('adult-biologi-05-q06','Vilken vävnad förbinder skelettmuskel med ben?','Sena','Senor överför muskelkraft.','Senor överför kraft från skelettmuskler till skelettet. Ledband förbinder i stället främst ben med ben och stabiliserar leder.'),
('adult-samhallskunskap-05-q01-a47','Vilken skillnad finns mellan Europeiska rådet och Europeiska unionens råd?','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar','Organen har olika deltagare och uppgifter även om namnen liknar varandra.','Europeiska rådet består bland annat av medlemsländernas stats- och regeringschefer och anger EU:s övergripande politiska riktning. Europeiska unionens råd samlar medlemsländernas ministrar och deltar bland annat i lagstiftningen.'),
('adult-allmanbildning-12-q08','Vad är ett skjutmått främst avsett för?','Mätning av bland annat yttre, inre och djupmått','Verktyget har käftar och ofta en djupmätare.','Skjutmåttet har yttre och inre mätkäftar samt ofta en djupmätare. Det används för att mäta exempelvis diameter, bredd och håldjup.'),
('adult-allmanbildning-01-q05','Vilken konstnär målade Nattvakten?','Rembrandt','Gruppporträttet målades 1642.','Nattvakten målades av Rembrandt 1642. Det är ett grupporträtt av ett nederländskt borgargarde från den nederländska guldåldern.'),
('adult-engelska-05-q08-r49','Choose the modal expressing obligation: We ___ finish before noon; it is a compulsory deadline.','must','Must expresses obligation.','Must expresses a strong obligation: the deadline is compulsory. May expresses permission or possibility, and might expresses possibility.'),
('svenska-25-p6','Vilket ord är ett räkneord?','sju','Sju anger antal.','Sju talar om hur många det finns, till exempel sju äpplen. Ord som anger antal eller ordning kallas räkneord.'),
('engelska-1-p3','What does “between” mean?','mellan','Between betyder mellan.','Between betyder mellan: The ball is between two chairs betyder att bollen är mellan två stolar.'),
('engelska-2-p8-r29','Which sentence describes a car that is moving slowly?','The car is slow.','Slow betyder långsam.','Slow beskriver något långsamt. The car is slow betyder att bilen är långsam. The car is fast betyder motsatsen.'),
('engelska-3-p2-r29','Which one is used for cutting paper?','scissors','Scissors betyder sax.','Scissors betyder sax. På engelska används oftast pluralformen: a pair of scissors är en sax.'),
('engelska-3-p7-r29','Read: “Eva has a little brown rabbit.” What animal does Eva have?','A rabbit','Rabbit betyder kanin.','I meningen är rabbit djuret, medan little och brown berättar hur det ser ut. Eva har alltså en liten brun kanin.'),
('engelska-3-p8-r29','Which sentence tells you the weather is windy?','It is windy.','Windy betyder blåsigt.','Wind betyder vind och windy beskriver att det blåser. It is windy betyder att det är blåsigt.'),
('engelska-5-p7-r29','Read the sign “OPEN”. What does it mean?','Öppet','Open betyder öppet.','OPEN på en skylt betyder att det är öppet. Motsatsen är CLOSED, alltså stängt.'),
('engelska-6-p2','Choose the correct word: “They ___ playing football.”','are','They använder are.','Med they använder du are: They are playing football, de spelar fotboll just nu. I använder am och he eller she använder is.'),
('engelska-6-p8-r29','Which word means “päron”?','pear','Pear betyder päron.','Pear är päron. Apple är äpple och peach är persika.'),
('engelska-9-p2','Which word means a group of people related to each other, such as parents and children?','family','Family betyder familj.','Family betyder familj, till exempel föräldrar och barn. Relatives betyder släktingar.'),
('engelska-9-p7-r29','Which word means “hundvalp”?','puppy','Puppy betyder hundvalp.','Puppy är en hundvalp. Kitten är en kattunge och dog betyder hund.'),
('engelska-9-p9-r29','What do you put on your feet before your shoes?','socks','Socks betyder strumpor.','Socks är strumpor. Du har dem på fötterna under skorna. Shoes betyder skor.'),
('engelska-9-p10-r29','The message says “See you on Sunday!” On which day will you meet?','Söndag','Sunday betyder söndag.','Sunday betyder söndag. See you on Sunday betyder vi ses på söndag.'),
('engelska-23-p6-r29','What does “I''m hungry” mean?','Jag är hungrig.','Hungry betyder hungrig.','I''m är kort för I am och hungry betyder hungrig. Hela meningen blir jag är hungrig.'),
('engelska-27-p3-r29','The shop sign says “EXIT”. What does it mean?','Utgång','Exit betyder utgång.','EXIT visar vägen ut ur en byggnad. ENTRANCE betyder ingång.'),
('engelska-27-p5','What does “careful” mean?','försiktig','Careful means försiktig.','Careful betyder försiktig eller noggrann. Be careful! betyder Var försiktig!'),
('engelska-27-p7-r29','Which word means “långsam”?','slow','Slow betyder långsam.','Slow betyder långsam. Fast betyder snabb. A slow train är ett långsamt tåg.'),
('engelska-27-p8-r29','What does “Turn left” mean?','Sväng vänster','Left betyder vänster.','Turn betyder sväng och left betyder vänster. Turn right är sväng höger.'),
('engelska-28-p6','Choose the connector: “I was tired, ___ I finished.”','but','But signals contrast.','But betyder men och visar en motsats: personen var trött men gjorde klart uppgiften ändå.'),
('engelska-28-p7-r29','Read: “Anna takes her umbrella when it rains.” What does she take?','An umbrella','Umbrella betyder paraply.','Umbrella är paraply. When it rains berättar när Anna tar det, alltså när det regnar.'),
('engelska-14-p7-r29','Which word fits: “My old bike is heavier; this new one is ___.”','lighter','Lighter betyder lättare.','Heavy betyder tung och heavier tyngre. Lighter betyder lättare och passar när den nya cykeln väger mindre.'),
('engelska-14-p10-r29','Which word completes: “The teacher explained it ___, so everyone understood.”','clearly','Clearly betyder tydligt.','Clearly betyder tydligt och beskriver hur läraren förklarade. Clear är adjektivet, clearly är adverbet.'),
('engelska-25-p4-r29','“The forecast says it will be foggy.” What may be difficult?','Seeing far ahead','Foggy betyder dimmigt.','Foggy betyder dimmigt. Små vattendroppar i luften gör att det blir svårare att se långt framför sig.'),
('engelska-16-p1','What does “reliable source” mean?','en pålitlig källa','Reliable betyder pålitlig.','Reliable betyder pålitlig och source betyder källa. En pålitlig källa ger uppgifter som går att lita på efter granskning.'),
('geografi-block-9-d3-r30','Hur kan träd och gräs bidra till att minska jorderosion?','Rötterna håller ihop jorden','Rötter stabiliserar marken.','Rötter binder jordpartiklarna och vegetation bromsar vatten och vind. Därför kan mindre jord föras bort.'),
('biologi-20-p4-r34','Varför kan en växt inte tillverka lika mycket socker genom fotosyntes i mörker?','Utan ljus saknas energikällan för processen','Fotosyntes behöver ljusenergi.','Fotosyntesen använder ljusenergi för att omvandla vatten och koldioxid till socker och syre. I mörker saknas energin för denna process.'),
('fr-1-p7','Vilket ord betyder ”ja” på franska?','Oui','Oui betyder ja.','Oui betyder ja. Om någon frågar Tu parles français ? (Talar du franska?) kan du svara Oui.'),
('fr-1-p8','Vad betyder ”Non”?','Nej','Non betyder nej.','Non betyder nej. Det är motsatsen till oui, som betyder ja.'),
('matte-32-p1','Hur mycket är 2 + 3?','5','Lägg ihop talen.','Börja på 2 och räkna 3 steg framåt. Då hamnar du på 5. Alltså är 2 + 3 = 5.'),
('matte-32-p2','Hur mycket är 3 + 5?','8','Lägg ihop talen.','Börja på 3 och räkna 5 steg framåt. Då hamnar du på 8. Alltså är 3 + 5 = 8.'),
('matte-32-p3','Hur mycket är 4 + 7?','11','Lägg ihop talen.','Dela 7 i 6 och 1. 4 + 6 blir 10. Lägg till 1 så får du 11.'),
('matte-32-p4','Hur mycket är 5 + 9?','14','Lägg ihop talen.','Dela 9 i 5 och 4. 5 + 5 blir 10. Lägg till 4 så får du 14.'),
('matte-32-p5','Hur mycket är 6 + 3?','9','Lägg ihop talen.','Börja på 6 och räkna 3 steg framåt. Då hamnar du på 9. Alltså är 6 + 3 = 9.'),
('matte-32-p6','Hur mycket är 7 + 5?','12','Lägg ihop talen.','Dela 5 i 3 och 2. 7 + 3 blir 10. Lägg till 2 så får du 12.'),
('matte-32-p7','Hur mycket är 8 + 7?','15','Lägg ihop talen.','Dela 7 i 2 och 5. 8 + 2 blir 10. Lägg till 5 så får du 15.'),
('matte-32-p8','Hur mycket är 9 + 9?','18','Lägg ihop talen.','Dela 9 i 1 och 8. 9 + 1 blir 10. Lägg till 8 så får du 18.'),
('matte-32-p9','Hur mycket är 10 + 3?','13','Lägg ihop talen.','Börja på 10 och räkna 3 steg framåt. Då hamnar du på 13. Alltså är 10 + 3 = 13.'),
('matte-32-p10','Hur mycket är 11 + 5?','16','Lägg ihop talen.','Börja på 11 och räkna 5 steg framåt. Då hamnar du på 16. Alltså är 11 + 5 = 16.'),
('matte-33-p1','Vad är 3 + 2?','5','Addera talen.','Börja på 3 och räkna 2 steg framåt. Då hamnar du på 5. Alltså är 3 + 2 = 5.'),
('matte-g5-mirror-17-p-1','Hur mycket är 2 + 3?','5','Lägg ihop talen.','Börja på 2 och räkna 3 steg framåt. Då hamnar du på 5. Alltså är 2 + 3 = 5.'),
('matte-g5-mirror-17-p-2','Hur mycket är 3 + 5?','8','Lägg ihop talen.','Börja på 3 och räkna 5 steg framåt. Då hamnar du på 8. Alltså är 3 + 5 = 8.'),
('matte-g5-mirror-17-p-3','Hur mycket är 4 + 7?','11','Lägg ihop talen.','Dela 7 i 6 och 1. 4 + 6 blir 10. Lägg till 1 så får du 11.'),
('matte-g5-mirror-17-p-4','Hur mycket är 5 + 9?','14','Lägg ihop talen.','Dela 9 i 5 och 4. 5 + 5 blir 10. Lägg till 4 så får du 14.'),
('matte-g5-mirror-17-p-5','Hur mycket är 6 + 3?','9','Lägg ihop talen.','Börja på 6 och räkna 3 steg framåt. Då hamnar du på 9. Alltså är 6 + 3 = 9.'),
('matte-g5-mirror-17-p-6','Hur mycket är 7 + 5?','12','Lägg ihop talen.','Dela 5 i 3 och 2. 7 + 3 blir 10. Lägg till 2 så får du 12.'),
('matte-g5-mirror-17-p-7','Hur mycket är 8 + 7?','15','Lägg ihop talen.','Dela 7 i 2 och 5. 8 + 2 blir 10. Lägg till 5 så får du 15.'),
('matte-g5-mirror-17-p-8','Hur mycket är 9 + 9?','18','Lägg ihop talen.','Dela 9 i 1 och 8. 9 + 1 blir 10. Lägg till 8 så får du 18.'),
('matte-g5-mirror-17-p-9','Hur mycket är 10 + 3?','13','Lägg ihop talen.','Börja på 10 och räkna 3 steg framåt. Då hamnar du på 13. Alltså är 10 + 3 = 13.'),
('matte-g5-mirror-17-p-10','Hur mycket är 11 + 5?','16','Lägg ihop talen.','Börja på 11 och räkna 5 steg framåt. Då hamnar du på 16. Alltså är 11 + 5 = 16.'),
('matte-g5-mirror-18-p-1','Vad är 3 + 2?','5','Addera talen.','Börja på 3 och räkna 2 steg framåt. Då hamnar du på 5. Alltså är 3 + 2 = 5.'),
('de-3-p10','Vad betyder ”zehn”?','Tio','Zehn betyder tio.','Zehn är talet 10. Repetera talföljden: neun (9), zehn (10), elf (11).'),
('de-3-p2','Vad betyder ”zwei”?','Två','Zwei betyder två.','Zwei är talet 2. Repetera talföljden: eins (1), zwei (2), drei (3).'),
('de-3-p3','Vilket tal betyder ”drei”?','Tre','Drei betyder tre.','Drei är talet 3. Repetera talföljden: zwei (2), drei (3), vier (4).'),
('de-3-p4','Vad betyder ”vier”?','Fyra','Vier betyder fyra.','Vier är talet 4. Repetera talföljden: drei (3), vier (4), fünf (5).'),
('de-3-p5','Vilket tal är ”fünf”?','Fem','Fünf betyder fem.','Fünf är talet 5. Repetera talföljden: vier (4), fünf (5), sechs (6).'),
('de-3-p6','Vad betyder ”sechs”?','Sex','Sechs betyder sex.','Sechs är talet 6. Repetera talföljden: fünf (5), sechs (6), sieben (7).'),
('de-3-p7','Vilket tal betyder ”sieben”?','Sju','Sieben betyder sju.','Sieben är talet 7. Repetera talföljden: sechs (6), sieben (7), acht (8).'),
('de-3-p8','Vad betyder ”acht”?','Åtta','Acht betyder åtta.','Acht är talet 8. Repetera talföljden: sieben (7), acht (8), neun (9).'),
('de-3-p9','Vilket tal är ”neun”?','Nio','Neun betyder nio.','Neun är talet 9. Repetera talföljden: acht (8), neun (9), zehn (10).'),
('fr-10-p2','Vad betyder ”mardi”?','Tisdag','Mardi betyder tisdag.','Mardi är tisdag, dagen efter lundi (måndag) och före mercredi (onsdag).'),
('fr-10-p3','Vilken dag är ”mercredi”?','Onsdag','Mercredi betyder onsdag.','Mercredi är onsdag. Den kommer efter mardi (tisdag) och före jeudi (torsdag).'),
('fr-10-p4','Vad betyder ”jeudi”?','Torsdag','Jeudi betyder torsdag.','Jeudi är torsdag, mellan mercredi (onsdag) och vendredi (fredag).'),
('fr-10-p5','Vilken veckodag är ”vendredi”?','Fredag','Vendredi betyder fredag.','Vendredi är fredag, dagen före samedi (lördag). På franska skrivs veckodagar normalt med liten bokstav.'),
('fr-10-p6','Vad betyder ”samedi”?','Lördag','Samedi betyder lördag.','Samedi är lördag. Helgen heter le week-end och omfattar samedi och dimanche.'),
('fr-10-p7','Vilken dag betyder ”dimanche”?','Söndag','Dimanche betyder söndag.','Dimanche är söndag, dagen efter samedi (lördag) och före lundi (måndag).'),
('fr-10-p8','Vad betyder ”aujourd''hui”?','Idag','Aujourd''hui betyder idag.','Aujourd''hui betyder idag. Aujourd''hui, il fait beau betyder Idag är det fint väder.'),
('fr-3-p10','Vilket tal betyder ”dix”?','Tio','Dix betyder tio.','Dix är talet 10. Repetera talföljden: neuf (9), dix (10), onze (11).'),
('fr-3-p2','Vilket tal betyder ”deux”?','Två','Deux betyder två.','Deux är talet 2. Repetera talföljden: un (1), deux (2), trois (3).'),
('fr-3-p3','Vad betyder ”trois”?','Tre','Trois betyder tre.','Trois är talet 3. Repetera talföljden: deux (2), trois (3), quatre (4).'),
('fr-3-p4','Vilket franskt ord betyder fyra?','Quatre','Quatre betyder fyra.','Quatre är talet 4. Repetera talföljden: trois (3), quatre (4), cinq (5).'),
('fr-3-p5','Vad betyder ”cinq”?','Fem','Cinq betyder fem.','Cinq är talet 5. Repetera talföljden: quatre (4), cinq (5), six (6).'),
('fr-3-p6','Vilket tal är ”six”?','Sex','Six betyder sex.','Six är talet 6. Repetera talföljden: cinq (5), six (6), sept (7).'),
('fr-3-p7','Vad betyder ”sept”?','Sju','Sept betyder sju.','Sept är talet 7. Repetera talföljden: six (6), sept (7), huit (8).'),
('fr-3-p8','Vilket franskt ord betyder åtta?','Huit','Huit betyder åtta.','Huit är talet 8. Repetera talföljden: sept (7), huit (8), neuf (9).'),
('fr-4-p1','Vilken färg betyder ”rouge”?','Röd','Rouge betyder röd.','Rouge betyder röd. Une pomme rouge är ett rött äpple; ordet rouge har samma form här oavsett genus.'),
('fr-4-p4','Vad betyder ”jaune”?','Gul','Jaune betyder gul.','Jaune betyder gul. Un citron jaune är en gul citron. Adjektivet står här efter substantivet.'),
('fr-6-p10','Vad betyder verbet ”lire”?','Läsa','Lire betyder läsa.','Lire betyder läsa. Je lis un livre betyder Jag läser en bok; lis är formen med je.'),
('fr-6-p9','Vad betyder verbet ”écouter”?','Lyssna','Écouter betyder lyssna.','Écouter betyder lyssna på. J''écoute de la musique betyder Jag lyssnar på musik.'),
('franska-extra-223-1-4-0','Vad betyder ”Bienvenue”?','Välkommen','Bienvenue betyder välkommen.','Bienvenue betyder välkommen. Du kan säga Bienvenue à Paris!, alltså Välkommen till Paris!'),
('franska-extra-223-3-1-0','Vad betyder ”seize”?','sexton','seize betyder sexton.','Seize är talet 16. Repetera talföljden: quinze (15), seize (16), dix-sept (17).'),
('franska-extra-223-3-1-1-r46','Hur skrivs talet 11 på franska?','onze','Onze är elva.','Onze är talet 11. Repetera talföljden: dix (10), onze (11), douze (12).'),
('franska-extra-223-3-2-0','Vad betyder ”dix-sept”?','sjutton','dix-sept betyder sjutton.','Dix-sept är talet 17. Repetera talföljden: seize (16), dix-sept (17), dix-huit (18). Här bildas talet med dix (10) och sept (7).'),
('franska-extra-223-3-2-1-r46','Vilket franskt tal är 12?','douze','Douze är tolv.','Douze är talet 12. Repetera talföljden: onze (11), douze (12), treize (13).'),
('franska-extra-223-3-3-0','Vad betyder ”dix-huit”?','arton','dix-huit betyder arton.','Dix-huit är talet 18. Repetera talföljden: dix-sept (17), dix-huit (18), dix-neuf (19). Här bildas talet med dix (10) och huit (8).'),
('franska-extra-223-3-3-1-r46','Vad betyder ”treize”?','Tretton','Treize är tretton.','Treize är talet 13. Repetera talföljden: douze (12), treize (13), quatorze (14).'),
('franska-extra-223-3-4-0','Vad betyder ”dix-neuf”?','nitton','dix-neuf betyder nitton.','Dix-neuf är talet 19. Repetera talföljden: dix-huit (18), dix-neuf (19), vingt (20). Här bildas talet med dix (10) och neuf (9).'),
('franska-extra-223-3-4-1-r46','Du ser priset 14 euro. Vilket är talet på franska?','quatorze','Quatorze betyder fjorton.','Quatorze är talet 14. Repetera talföljden: treize (13), quatorze (14), quinze (15).'),
('franska-extra-223-3-5-0','Vad betyder ”vingt”?','tjugo','vingt betyder tjugo.','Vingt är talet 20. Repetera talföljden: dix-neuf (19), vingt (20), vingt-et-un (21).'),
('franska-extra-223-3-5-1-r46','Hur skrivs talet 15 på franska?','quinze','Quinze betyder femton.','Quinze är talet 15. Repetera talföljden: quatorze (14), quinze (15), seize (16).'),
('tyska-extra-223-3-1-0','Vad betyder ”sechzehn”?','sexton','sechzehn betyder sexton.','Sechzehn är talet 16. Repetera talföljden: fünfzehn (15), sechzehn (16), siebzehn (17). Observera den förkortade stammen före -zehn.'),
('tyska-extra-223-3-1-1-r46','Hur skrivs talet 11 på tyska?','elf','Elf är elva.','Elf är talet 11. Repetera talföljden: zehn (10), elf (11), zwölf (12).'),
('tyska-extra-223-3-2-0','Vad betyder ”siebzehn”?','sjutton','siebzehn betyder sjutton.','Siebzehn är talet 17. Repetera talföljden: sechzehn (16), siebzehn (17), achtzehn (18). Observera den förkortade stammen före -zehn.'),
('tyska-extra-223-3-2-1-r46','Vilket tyskt tal är 12?','zwölf','Zwölf betyder tolv.','Zwölf är talet 12. Repetera talföljden: elf (11), zwölf (12), dreizehn (13).'),
('tyska-extra-223-3-3-0','Vad betyder ”achtzehn”?','arton','achtzehn betyder arton.','Achtzehn är talet 18. Repetera talföljden: siebzehn (17), achtzehn (18), neunzehn (19). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-3-1-r46','Vad betyder ”dreizehn”?','Tretton','Dreizehn betyder tretton.','Dreizehn är talet 13. Repetera talföljden: zwölf (12), dreizehn (13), vierzehn (14). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-4-0','Vad betyder ”neunzehn”?','nitton','neunzehn betyder nitton.','Neunzehn är talet 19. Repetera talföljden: achtzehn (18), neunzehn (19), zwanzig (20). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-4-1-r46','Du ser priset 14 euro. Vilket är talet på tyska?','vierzehn','Vierzehn är fjorton.','Vierzehn är talet 14. Repetera talföljden: dreizehn (13), vierzehn (14), fünfzehn (15). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-5-0','Vad betyder ”zwanzig”?','tjugo','zwanzig betyder tjugo.','Zwanzig är talet 20. Repetera talföljden: neunzehn (19), zwanzig (20), einundzwanzig (21).'),
('tyska-extra-223-3-5-1-r46','Hur skrivs talet 15 på tyska?','fünfzehn','Fünfzehn betyder femton.','Fünfzehn är talet 15. Repetera talföljden: vierzehn (14), fünfzehn (15), sechzehn (16). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('de-1-p7','Vad betyder ”Danke”?','Tack','Danke betyder tack.','Danke betyder tack. Du kan svara Danke schön när någon hjälper dig; Bitte kan betyda varsågod.'),
('de-10-p10','Vad betyder ”gestern”?','Igår','Gestern betyder igår.','Gestern betyder igår. Gestern war ich zu Hause betyder Igår var jag hemma.'),
('de-10-p2','Vad betyder ”Dienstag”?','Tisdag','Dienstag betyder tisdag.','Dienstag är tisdag, dagen efter Montag (måndag) och före Mittwoch (onsdag).'),
('de-10-p3','Vilken dag är ”Mittwoch”?','Onsdag','Mittwoch betyder onsdag.','Mittwoch är onsdag. Mitt och Woche hör ihop med veckans mitt.'),
('de-10-p4','Vad betyder ”Donnerstag”?','Torsdag','Donnerstag betyder torsdag.','Donnerstag är torsdag, mellan Mittwoch (onsdag) och Freitag (fredag).'),
('de-10-p5','Vilken veckodag är ”Freitag”?','Fredag','Freitag betyder fredag.','Freitag är fredag, dagen före Samstag (lördag). Veckodagar skrivs med stor bokstav på tyska.'),
('de-10-p6','Vad betyder ”Samstag”?','Lördag','Samstag betyder lördag.','Samstag är lördag. Das Wochenende omfattar Samstag och Sonntag.'),
('de-10-p7','Vilken dag betyder ”Sonntag”?','Söndag','Sonntag betyder söndag.','Sonntag är söndag, dagen efter Samstag (lördag) och före Montag (måndag).'),
('de-10-p8','Vad betyder ”heute”?','Idag','Heute betyder idag.','Heute betyder idag. Heute ist Montag betyder Idag är det måndag.'),
('de-11-p10','Vad betyder ”aber”?','Men','Aber betyder men.','Aber betyder men och binder ihop motsatser: Ich bin müde, aber ich lerne (Jag är trött, men jag lär mig).'),
('de-12-p2','Vad betyder ”auf”?','På','Auf betyder på.','Auf betyder på, som i Das Buch liegt auf dem Tisch: Boken ligger på bordet.'),
('de-12-p3','Vad betyder ”unter”?','Under','Unter betyder under.','Unter betyder under. Die Katze ist unter dem Tisch betyder Katten är under bordet.'),
('de-12-p5','Vad betyder ”hinter”?','Bakom','Hinter betyder bakom.','Hinter betyder bakom. Hinter dem Haus betyder bakom huset.'),
('de-12-p6','Vad betyder ”neben”?','Bredvid','Neben betyder bredvid.','Neben betyder bredvid. Neben der Tür betyder bredvid dörren.'),
('de-12-p7','Vad betyder ”zwischen”?','Mellan','Zwischen betyder mellan.','Zwischen betyder mellan. Zwischen zwei Häusern betyder mellan två hus.'),
('de-4-p1','Vilken färg betyder ”rot”?','Röd','Rot betyder röd.','Rot betyder röd. Die Tomate ist rot betyder Tomaten är röd.'),
('de-4-p10','Vad betyder ”grau”?','Grå','Grau betyder grå.','Grau betyder grå. Der Himmel ist grau betyder Himlen är grå.'),
('de-4-p2','Vad betyder ”blau”?','Blå','Blau betyder blå.','Blau betyder blå. Der Himmel ist blau betyder Himlen är blå.'),
('de-4-p3','Vilken färg är ”grün”?','Grön','Grün betyder grön.','Grün betyder grön. Das Gras ist grün betyder Gräset är grönt. Lägg märke till ü.'),
('de-4-p4','Vad betyder ”gelb”?','Gul','Gelb betyder gul.','Gelb betyder gul. Die Banane ist gelb betyder Bananen är gul.'),
('de-4-p5','Vilken färg betyder ”schwarz”?','Svart','Schwarz betyder svart.','Schwarz betyder svart. Die Katze ist schwarz betyder Katten är svart.'),
('de-4-p6','Vad betyder ”weiß”?','Vit','Weiß betyder vit.','Weiß betyder vit. Der Schnee ist weiß betyder Snön är vit. Lägg märke till bokstaven ß.'),
('de-6-p10','Vad betyder verbet ”schreiben”?','Skriva','Schreiben betyder skriva.','Schreiben betyder skriva. Ich schreibe einen Brief betyder Jag skriver ett brev.'),
('de-6-p9','Vad betyder verbet ”lesen”?','Läsa','Lesen betyder läsa.','Lesen betyder läsa. Ich lese ein Buch betyder Jag läser en bok; lese är formen med ich.'),
('fr-10-p10','Vad betyder ”hier”?','Igår','Hier betyder igår.','Hier betyder igår. Hier, j''étais à l''école betyder Igår var jag i skolan.'),
('fr-10-p9','Vad betyder ”demain” som tidsord?','Imorgon','Demain betyder imorgon.','Demain betyder imorgon. À demain! betyder Vi ses imorgon!'),
('fr-11-p10','Vad betyder ”mais”?','Men','Mais betyder men.','Mais betyder men och binder ihop två tankar som kontrasterar: Je suis fatigué, mais je travaille (Jag är trött, men jag arbetar).'),
('fr-12-p2','Vad betyder ”sur”?','På','Sur betyder på.','Sur betyder på, till exempel Le livre est sur la table: Boken ligger på bordet.'),
('fr-12-p3','Vad betyder ”sous”?','Under','Sous betyder under.','Sous betyder under. Le chat est sous la chaise betyder Katten är under stolen.'),
('fr-12-p4','Vad betyder ”devant”?','Framför','Devant betyder framför.','Devant betyder framför. Je suis devant la maison betyder Jag är framför huset.'),
('fr-12-p5','Vad betyder ”derrière”?','Bakom','Derrière betyder bakom.','Derrière betyder bakom. Le chien est derrière la porte betyder Hunden är bakom dörren.'),
('fr-12-p7','Vad betyder ”entre”?','Mellan','Entre betyder mellan.','Entre betyder mellan. Entre deux maisons betyder mellan två hus.'),
('franska-extra-223-12-2-1-r46','Vad betyder ”Le chat est sous la table”?','Katten är under bordet','Sous betyder under.','Le chat är katten, est är är, sous betyder under och la table är bordet. Hela meningen blir Katten är under bordet.'),
('tyska-extra-223-12-1-0','Vad betyder ”oberhalb”?','ovanför','oberhalb betyder ovanför.','Oberhalb betyder ovanför, till exempel oberhalb der Stadt: ovanför staden. Motsatsen är unterhalb.'),
('tyska-extra-223-12-2-0','Vad betyder ”unterhalb”?','nedanför','unterhalb betyder nedanför.','Unterhalb betyder nedanför, till exempel unterhalb der Brücke: nedanför bron. Motsatsen är oberhalb.'),
('tyska-extra-223-12-5-0','Vad betyder ”gegenüber”?','mittemot','gegenüber betyder mittemot.','Gegenüber betyder mittemot. Gegenüber dem Bahnhof betyder mittemot stationen.'),
('tyska-extra-223-4-3-0','Vad betyder ”braun”?','brun','braun betyder brun.','Braun betyder brun. Der Hund ist braun betyder Hunden är brun.'),
('tyska-extra-223-9-1-1-r46','Vad betyder ”das Badezimmer”?','Badrummet','Badezimmer betyder badrum.','Das Badezimmer är badrummet. Bad betyder bad och Zimmer betyder rum. Tyska substantiv skrivs med stor bokstav.'),
('tyska-extra-223-9-2-1-r46','Hur säger man ”vardagsrummet” på tyska?','das Wohnzimmer','Wohnzimmer betyder vardagsrum.','Das Wohnzimmer betyder vardagsrummet. Zimmer betyder rum och wohnen betyder bo. Kom ihåg artikeln das.'),
('adult-allmanbildning-04-q10','Vem lade fram en modell med naturligt urval i Om arternas uppkomst?','Charles Darwin','Boken publicerades 1859.','Darwin beskrev naturligt urval i Om arternas uppkomst (1859). Ärftliga variationer som gynnar överlevnad och fortplantning kan bli vanligare över generationer.'),
('adult-allmanbildning-06-q07-r472','Vad är allitteration?','Upprepning av inledande ljud','Exempelvis ”vinden viner”.','Allitteration innebär att närliggande ord börjar med samma eller liknande ljud, som vinden viner. Det skiljer sig från slutrim, där ordens slutljud liknar varandra.'),
('adult-allmanbildning-08-q08','Vad är en krypterad datas huvudsakliga egenskap?','Innehållet görs oläsbart utan lämplig nyckel','Kryptering skyddar konfidentialitet.','Kryptering omvandlar läsbar klartext till chiffertext med hjälp av en algoritm och nyckel. En behörig mottagare med rätt nyckel kan återställa innehållet.'),
('adult-allmanbildning-10-q01','Vad är amortering?','Återbetalning av kapitalbelopp','Amortering minskar skulden.','Amortering är återbetalning av själva lånebeloppet, till skillnad från ränta som är kostnaden för lånet. Om du amorterar 1 000 kr minskar skulden med 1 000 kr.'),
('adult-allmanbildning-10-q05','Vad är en resultaträkning?','Sammanställning av intäkter och kostnader under en period','Skillnaden ger resultatet.','Resultaträkningen visar intäkter och kostnader under en period och hur skillnaden ger vinst eller förlust. Balansräkningen visar däremot tillgångar, skulder och eget kapital vid en viss tidpunkt.'),
('adult-allmanbildning-11-q06-r472','Vilken institution delar ut Nobelpriset i litteratur?','Svenska Akademien','Akademien utser litteraturpristagaren.','Svenska Akademien utser Nobelpristagaren i litteratur. Det är en annan prisutdelande institution än Kungliga Vetenskapsakademien, som utser pristagare i fysik och kemi.'),
('adult-allmanbildning-11-q10-r472','Vilken svensk arkitekt är känd för Stockholms stadshus?','Ragnar Östberg','Stadshuset invigdes 1923.','Ragnar Östberg var ansvarig arkitekt för Stockholms stadshus, som invigdes 1923. Byggnadens torn och läge vid vattnet är utmärkande delar av hans förslag.'),
('adult-allmanbildning-12-q05','Vad innebär härdning av stål i metallurgisk mening?','Värmebehandling som kan höja hårdheten genom förändrad mikrostruktur','Processen påverkar materialegenskaperna.','Vid konventionell härdning av lämpliga stål värms materialet och kyls så att mikrostrukturen förändras, ofta till hård martensit. Efterföljande anlöpning kan förbättra segheten.'),
('adult-biologi-06-q09-r472','Vilken grupp av mikroorganismer omfattar jäst och mögel?','Svampar','Svampar är eukaryoter.','Jäst och mögel hör till svampriket och har celler med cellkärna. Jäst är oftast encellig, medan mögelsvampar vanligen växer som trådar, hyfer.'),
('adult-engelska-11-q02','Choose: The woman ___ car was damaged contacted the company.','whose','Whose expresses possession.','Whose är den relativa formen som anger ägande: the woman whose car was damaged, kvinnan vars bil skadades. Who syftar på personen, medan which normalt syftar på en sak.'),
('adult-kemi-04-q06-a50','Vad händer normalt med pH när en stark syra späds med vatten?','Det stiger mot neutralt pH','Utspädning minskar oxoniumjonkoncentrationen.','När en stark syra späds minskar normalt oxoniumjonernas koncentration. Eftersom pH är den negativa logaritmen av vätejonaktiviteten stiger pH mot det neutrala värdet.'),
('adult-kemi-05-q01','Vad innebär oxidation i modern elektrokemi?','Avgivande av elektroner','Oxidationstalet ökar.','Vid oxidation avges elektroner och oxidationstalet ökar. Exempel: Zn → Zn²⁺ + 2e⁻. Elektronerna kan tas upp av ett annat ämne som då reduceras.'),
('adult-kemi-05-q02','Vad innebär reduktion?','Upptagande av elektroner','Oxidationstalet minskar.','Vid reduktion tas elektroner upp och oxidationstalet minskar. Exempel: Cu²⁺ + 2e⁻ → Cu. En oxidation och en reduktion sker tillsammans i en redoxreaktion.'),
('adult-kemi-05-q05','Vad är en elektrolyt?','Medium med rörliga joner','Joner transporterar laddning.','En elektrolyt innehåller rörliga joner som kan transportera elektrisk laddning, till exempel en saltlösning. Elektronerna transporteras däremot i den yttre metalliska ledaren.'),
('adult-kemi-06-q02-r472','Vilken funktionell grupp innefattar karboxylsyror?','Karboxylgrupp','Gruppen skrivs COOH.','Karboxylgruppen skrivs –COOH och består av en karbonylgrupp och en hydroxylgrupp på samma kolatom. Den kan avge en proton och bilda en karboxylatjon.'),
('mil-252-engelska-4-03','Vilket ordval är korrekt: ”The evidence is ___ to establish causation.”?','insufficient','Insufficient betyder otillräcklig.','Insufficient betyder otillräcklig. Meningen säger att bevisningen inte räcker för att fastställa orsakssamband. Sufficient skulle betyda att den räcker.'),
('mil-252-fysik-5-03','En fotons våglängd halveras i vakuum. Hur ändras fotonens rörelsemängd?','Den fördubblas','p = h/λ.','Fotonens rörelsemängd är p = h/λ, där h är Plancks konstant och λ våglängden. När λ halveras fördubblas kvoten och därmed rörelsemängden.'),
('mil-253-engelska-4-02','Vilket ord är närmast motsatsen till ”meticulous”?','Careless','Careless betyder vårdslös.','Meticulous betyder mycket noggrann, medan careless betyder slarvig eller vårdslös. Orden beskriver motsatta sätt att utföra en uppgift.'),
('mil-253-fysik-3-04','Vad händer med vattnets tryck vid botten av en behållare om vattenhöjden fördubblas men ytans övertryck är noll?','Övertrycket fördubblas','p = ρgh.','Det hydrostatiska övertrycket är ρgh, där ρ är densiteten, g tyngdaccelerationen och h vattendjupet. Om densiteten och g är konstanta ger dubblerad höjd dubbelt övertryck.'),
('mil-253-logik-4-04','En mängd S har 4 olika element. Hur många delmängder innehåller exakt två element?','6','C(4,2) = 6.','Du kan välja det första elementet på fyra sätt och det andra på tre sätt. Varje oordnat par räknas två gånger, så 4 × 3 / 2 = 6.'),
('mil-253-matte-3-04','En cylinder har dubbelt så stor radie men halva höjden som en annan. Hur förhåller sig volymerna?','Den första har dubbla volymen','π(2r)²(h/2) = 2πr²h.','Cylinderns volym är πr²h. Dubblerad radie ger fyra gånger basarean, medan halverad höjd ger faktorn 1/2. Totalt 4 × 1/2 = 2 gånger volymen.'),
('mil-255-historia-4-02','Vilket av följande årtal förknippas med den amerikanska självständighetsförklaringen?','1776','Självständighetsförklaringen antogs 1776.','Självständighetsförklaringen antogs 1776 och förklarade de tretton koloniernas självständighet från Storbritannien. USA:s konstitution tillkom senare, 1787.')
)
update aa_private.fm_catalog c set explanation=e.new_explanation
from edits e where c.id='fm-'||e.id and c.prompt=e.prompt and c.answer=e.answer and c.explanation=e.old_explanation;
with edits(id,prompt,answer,old_explanation,new_explanation) as (values
('matte-22-p3','Vad är 7 + 8?','15','Addera talen.','7 + 8 = 15. Dela 8 i 3 och 5: 7 + 3 blir 10 och ytterligare 5 blir 15.'),
('matte-23-p2','Vad är 6% av 2?','0.12','Procent betyder hundradelar.','Sex procent är 6 av 100, alltså 0,06. Multiplicera 2 med 0,06: 0,12.'),
('matte-g5-mirror-15-p-2','Vad är 6% av 2?','0.12','Procent betyder hundradelar.','Sex procent är 6 av 100, alltså 0,06. Multiplicera 2 med 0,06: 0,12.'),
('svenska-3-p1','Vilket ord är stavat rätt?','stjärna','Ordet stavas stjärna.','Stjärna skrivs med stj, trots att de tre bokstäverna tillsammans bildar ett sj-ljud. Jämför med stjäla.'),
('svenska-15-p4-r28','Du vill övertyga skolan om att införa en läshörna. Vilket argument ger bäst stöd åt förslaget?','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.','Argumentet kopplar förslaget till en konkret möjlig nytta.','Ett argument förklarar varför förslaget är bra. Här kopplas läshörnan till bättre koncentration, vilket kan hjälpa elever att läsa.'),
('engelska-1-p2','What does “behind” mean?','bakom','Behind betyder bakom.','Behind betyder bakom. Till exempel: The cat is behind the chair = Katten är bakom stolen.'),
('engelska-24-p7-r29','Which reply best answers “Why are you learning English?”','Because I want to talk to people in other countries.','Why frågar varför; because inleder ett skäl.','Why frågar efter orsaken. Because betyder eftersom och inleder därför ett svar som förklarar varför man lär sig engelska.'),
('geografi-24-p6-v30','Vilken världsdel ligger på jordens allra sydligaste del?','Antarktis','Antarktis omger Sydpolen.','Antarktis ligger runt Sydpolen och är en världsdel. Arktis ligger runt Nordpolen och består till stor del av hav.'),
('geografi-6-p1','Vad betyder ett samhälles sårbarhet inför en naturfara?','Hur lätt samhället kan drabbas och hur svårt det är att hantera följderna','Sårbarhet påverkas bland annat av byggnader, beredskap, ekonomi och människors möjligheter.','Sårbarhet handlar om hur känsligt ett samhälle är när en fara inträffar. Till exempel kan ett område med dåligt byggnadsskydd och liten möjlighet till hjälp få större skador av samma storm.'),
('historia-14-p1-r31','Vad betyder emigration i svensk historia under 1800-talet?','Att människor flyttade från Sverige till andra länder','Emigration betyder utvandring.','Emigration betyder utvandring från ett land. Immigration betyder invandring till ett land. På 1800-talet utvandrade många svenskar.'),
('religion-25-p2','Vad kallas islams fastemånad?','Ramadan','Ramadan är fastemånaden.','Ramadan är en månad i den muslimska kalendern då många muslimer fastar från gryning till solnedgång. Det finns undantag från fastan.'),
('biology-repeatfix-g3-1','Vad visar en enkel näringskedja?','Hur energi förs vidare när organismer äter varandra','En näringskedja visar hur energi förs vidare mellan organismer.','En näringskedja visar hur energi förs vidare från en organism till nästa, till exempel gräs → hare → räv.'),
('bio6-v23-b6-q6','Vad är antibiotikaresistens?','När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade','Resistens gäller bakterier som inte längre påverkas tillräckligt av vissa antibiotika.','Antibiotika kan döda eller hämma känsliga bakterier. Resistenta bakterier påverkas mindre och kan överleva och föröka sig. Det är bakterierna, inte människan, som är resistenta.'),
('fysik-20-p3-r35','Vad anger strömstyrkan i en krets?','Hur mycket elektrisk laddning som passerar per sekund','Strömstyrka beskriver laddningsflöde och mäts i ampere.','Strömstyrka är hur mycket elektrisk laddning som passerar en punkt varje sekund. En ampere motsvarar en coulomb per sekund.'),
('kemi-8-p1-r36','Vad är en legering, till exempel brons?','Ett metalliskt material av minst två grundämnen','Legeringar kan kombineras för att få önskade materialegenskaper.','En legering är ett metalliskt material som innehåller minst två grundämnen, varav minst ett är en metall. Brons består vanligtvis huvudsakligen av koppar och tenn.'),
('samhällskunskap-1-p10','Vad bör den som leder klassrådet göra när två elever vill tala?','Ge båda möjlighet att tala i tur och ordning','Att lyssna på fler hjälper gruppen att förstå olika förslag.','När båda får tala i tur och ordning får klassrådet höra fler åsikter. Det gör mötet mer rättvist och hjälper gruppen att fatta genomtänkta beslut.'),
('fr-1-p4','Vad betyder ”Merci”?','Tack','Merci betyder tack.','Merci betyder tack på franska. Merci beaucoup betyder tack så mycket.'),
('de-1-p1','Vad betyder ”Hallo” på tyska?','Hej','Hallo betyder hej.','Hallo betyder hej på tyska och används som en vanlig hälsning. Guten Tag är en något mer formell hälsning.'),
('adult-matte-01-q01','Beräkna 17 + 3 × 6.','35','Multiplicera först: 3 × 6 = 18. Lägg sedan till 17.','Multiplikation går före addition: 3 × 6 = 18, sedan 17 + 18 = 35. Om additionen skulle göras först behövs parenteser.'),
('adult-logik-01-q01','Vilket tal fortsätter följden 5, 10, 15, 20 om skillnaden är konstant?','25','Varje steg ökar med 5. Nästa tal är 25.','Skillnaden mellan två följande tal är alltid 5. Därför fortsätter följden med 20 + 5 = 25.'),
('adult-geografi-01-q01-r472','Vilket land gränsar till både Spanien och Frankrike i Pyrenéerna?','Andorra','Andorra är en liten stat mellan Spanien och Frankrike.','Andorra ligger i bergskedjan Pyrenéerna mellan Frankrike och Spanien och har landgräns till båda länderna.'),
('adult-historia-02-q04-r472','Vilken medeltida union förenade Danmark, Norge och Sverige under en gemensam monark?','Kalmarunionen','Unionen upprättades 1397.','Kalmarunionen etablerades 1397 och förenade de tre nordiska kungarikena under en gemensam monark, även om deras lagar och institutioner inte blev identiska.'),
('adult-fysik-05-q02','Hur förändras hydrostatiskt tryck med djupet i en homogen vätska?','Ökar linjärt','Tryckskillnaden är ρgh.','Vätskans övertryck på djupet h är ρgh, där ρ är densitet och g tyngdacceleration. Vid konstant densitet ökar övertrycket linjärt med djupet.'),
('adult-fysik-05-q04','Vad mäter densitet?','Massa per volym','SI-enheten är kg/m³.','Densitet är massa per volym, ρ = m/V. SI-enheten är kg/m³; två lika stora föremål kan ha olika massa om deras densitet skiljer sig.'),
('adult-kemi-04-q01','Vad betecknar pH ungefär i en utspädd vattenlösning?','Negativa tiologaritmen av vätejonaktiviteten','Lägre pH betyder högre vätejonaktivitet.','pH definieras som minus tiologaritmen av vätejonaktiviteten. En sänkning med en pH-enhet innebär tio gånger högre vätejonaktivitet.'),
('adult-kemi-01-q01-r472','Vad anger atomnumret i periodiska systemet?','Protonantal','Protonantalet bestämmer grundämnet.','Atomnumret anger protonantalet i atomkärnan. Isotoper av samma grundämne har samma protonantal men olika antal neutroner.'),
('adult-biologi-02-q02','Vad är genotyp?','En individs genetiska sammansättning vid ett eller flera loci','Fenotypen påverkas ofta också av miljön.','Genotypen beskriver den genetiska sammansättningen, till exempel vilka alleler som finns vid ett visst locus. Fenotypen är observerbara egenskaper som kan påverkas av både genotyp och miljö.'),
('adult-biologi-05-q06','Vilken vävnad förbinder skelettmuskel med ben?','Sena','Senor överför muskelkraft.','Senor överför kraft från skelettmuskler till skelettet. Ledband förbinder i stället främst ben med ben och stabiliserar leder.'),
('adult-samhallskunskap-05-q01-a47','Vilken skillnad finns mellan Europeiska rådet och Europeiska unionens råd?','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar','Organen har olika deltagare och uppgifter även om namnen liknar varandra.','Europeiska rådet består bland annat av medlemsländernas stats- och regeringschefer och anger EU:s övergripande politiska riktning. Europeiska unionens råd samlar medlemsländernas ministrar och deltar bland annat i lagstiftningen.'),
('adult-allmanbildning-12-q08','Vad är ett skjutmått främst avsett för?','Mätning av bland annat yttre, inre och djupmått','Verktyget har käftar och ofta en djupmätare.','Skjutmåttet har yttre och inre mätkäftar samt ofta en djupmätare. Det används för att mäta exempelvis diameter, bredd och håldjup.'),
('adult-allmanbildning-01-q05','Vilken konstnär målade Nattvakten?','Rembrandt','Gruppporträttet målades 1642.','Nattvakten målades av Rembrandt 1642. Det är ett grupporträtt av ett nederländskt borgargarde från den nederländska guldåldern.'),
('adult-engelska-05-q08-r49','Choose the modal expressing obligation: We ___ finish before noon; it is a compulsory deadline.','must','Must expresses obligation.','Must expresses a strong obligation: the deadline is compulsory. May expresses permission or possibility, and might expresses possibility.'),
('svenska-25-p6','Vilket ord är ett räkneord?','sju','Sju anger antal.','Sju talar om hur många det finns, till exempel sju äpplen. Ord som anger antal eller ordning kallas räkneord.'),
('engelska-1-p3','What does “between” mean?','mellan','Between betyder mellan.','Between betyder mellan: The ball is between two chairs betyder att bollen är mellan två stolar.'),
('engelska-2-p8-r29','Which sentence describes a car that is moving slowly?','The car is slow.','Slow betyder långsam.','Slow beskriver något långsamt. The car is slow betyder att bilen är långsam. The car is fast betyder motsatsen.'),
('engelska-3-p2-r29','Which one is used for cutting paper?','scissors','Scissors betyder sax.','Scissors betyder sax. På engelska används oftast pluralformen: a pair of scissors är en sax.'),
('engelska-3-p7-r29','Read: “Eva has a little brown rabbit.” What animal does Eva have?','A rabbit','Rabbit betyder kanin.','I meningen är rabbit djuret, medan little och brown berättar hur det ser ut. Eva har alltså en liten brun kanin.'),
('engelska-3-p8-r29','Which sentence tells you the weather is windy?','It is windy.','Windy betyder blåsigt.','Wind betyder vind och windy beskriver att det blåser. It is windy betyder att det är blåsigt.'),
('engelska-5-p7-r29','Read the sign “OPEN”. What does it mean?','Öppet','Open betyder öppet.','OPEN på en skylt betyder att det är öppet. Motsatsen är CLOSED, alltså stängt.'),
('engelska-6-p2','Choose the correct word: “They ___ playing football.”','are','They använder are.','Med they använder du are: They are playing football, de spelar fotboll just nu. I använder am och he eller she använder is.'),
('engelska-6-p8-r29','Which word means “päron”?','pear','Pear betyder päron.','Pear är päron. Apple är äpple och peach är persika.'),
('engelska-9-p2','Which word means a group of people related to each other, such as parents and children?','family','Family betyder familj.','Family betyder familj, till exempel föräldrar och barn. Relatives betyder släktingar.'),
('engelska-9-p7-r29','Which word means “hundvalp”?','puppy','Puppy betyder hundvalp.','Puppy är en hundvalp. Kitten är en kattunge och dog betyder hund.'),
('engelska-9-p9-r29','What do you put on your feet before your shoes?','socks','Socks betyder strumpor.','Socks är strumpor. Du har dem på fötterna under skorna. Shoes betyder skor.'),
('engelska-9-p10-r29','The message says “See you on Sunday!” On which day will you meet?','Söndag','Sunday betyder söndag.','Sunday betyder söndag. See you on Sunday betyder vi ses på söndag.'),
('engelska-23-p6-r29','What does “I''m hungry” mean?','Jag är hungrig.','Hungry betyder hungrig.','I''m är kort för I am och hungry betyder hungrig. Hela meningen blir jag är hungrig.'),
('engelska-27-p3-r29','The shop sign says “EXIT”. What does it mean?','Utgång','Exit betyder utgång.','EXIT visar vägen ut ur en byggnad. ENTRANCE betyder ingång.'),
('engelska-27-p5','What does “careful” mean?','försiktig','Careful means försiktig.','Careful betyder försiktig eller noggrann. Be careful! betyder Var försiktig!'),
('engelska-27-p7-r29','Which word means “långsam”?','slow','Slow betyder långsam.','Slow betyder långsam. Fast betyder snabb. A slow train är ett långsamt tåg.'),
('engelska-27-p8-r29','What does “Turn left” mean?','Sväng vänster','Left betyder vänster.','Turn betyder sväng och left betyder vänster. Turn right är sväng höger.'),
('engelska-28-p6','Choose the connector: “I was tired, ___ I finished.”','but','But signals contrast.','But betyder men och visar en motsats: personen var trött men gjorde klart uppgiften ändå.'),
('engelska-28-p7-r29','Read: “Anna takes her umbrella when it rains.” What does she take?','An umbrella','Umbrella betyder paraply.','Umbrella är paraply. When it rains berättar när Anna tar det, alltså när det regnar.'),
('engelska-14-p7-r29','Which word fits: “My old bike is heavier; this new one is ___.”','lighter','Lighter betyder lättare.','Heavy betyder tung och heavier tyngre. Lighter betyder lättare och passar när den nya cykeln väger mindre.'),
('engelska-14-p10-r29','Which word completes: “The teacher explained it ___, so everyone understood.”','clearly','Clearly betyder tydligt.','Clearly betyder tydligt och beskriver hur läraren förklarade. Clear är adjektivet, clearly är adverbet.'),
('engelska-25-p4-r29','“The forecast says it will be foggy.” What may be difficult?','Seeing far ahead','Foggy betyder dimmigt.','Foggy betyder dimmigt. Små vattendroppar i luften gör att det blir svårare att se långt framför sig.'),
('engelska-16-p1','What does “reliable source” mean?','en pålitlig källa','Reliable betyder pålitlig.','Reliable betyder pålitlig och source betyder källa. En pålitlig källa ger uppgifter som går att lita på efter granskning.'),
('geografi-block-9-d3-r30','Hur kan träd och gräs bidra till att minska jorderosion?','Rötterna håller ihop jorden','Rötter stabiliserar marken.','Rötter binder jordpartiklarna och vegetation bromsar vatten och vind. Därför kan mindre jord föras bort.'),
('biologi-20-p4-r34','Varför kan en växt inte tillverka lika mycket socker genom fotosyntes i mörker?','Utan ljus saknas energikällan för processen','Fotosyntes behöver ljusenergi.','Fotosyntesen använder ljusenergi för att omvandla vatten och koldioxid till socker och syre. I mörker saknas energin för denna process.'),
('fr-1-p7','Vilket ord betyder ”ja” på franska?','Oui','Oui betyder ja.','Oui betyder ja. Om någon frågar Tu parles français ? (Talar du franska?) kan du svara Oui.'),
('fr-1-p8','Vad betyder ”Non”?','Nej','Non betyder nej.','Non betyder nej. Det är motsatsen till oui, som betyder ja.'),
('matte-32-p1','Hur mycket är 2 + 3?','5','Lägg ihop talen.','Börja på 2 och räkna 3 steg framåt. Då hamnar du på 5. Alltså är 2 + 3 = 5.'),
('matte-32-p2','Hur mycket är 3 + 5?','8','Lägg ihop talen.','Börja på 3 och räkna 5 steg framåt. Då hamnar du på 8. Alltså är 3 + 5 = 8.'),
('matte-32-p3','Hur mycket är 4 + 7?','11','Lägg ihop talen.','Dela 7 i 6 och 1. 4 + 6 blir 10. Lägg till 1 så får du 11.'),
('matte-32-p4','Hur mycket är 5 + 9?','14','Lägg ihop talen.','Dela 9 i 5 och 4. 5 + 5 blir 10. Lägg till 4 så får du 14.'),
('matte-32-p5','Hur mycket är 6 + 3?','9','Lägg ihop talen.','Börja på 6 och räkna 3 steg framåt. Då hamnar du på 9. Alltså är 6 + 3 = 9.'),
('matte-32-p6','Hur mycket är 7 + 5?','12','Lägg ihop talen.','Dela 5 i 3 och 2. 7 + 3 blir 10. Lägg till 2 så får du 12.'),
('matte-32-p7','Hur mycket är 8 + 7?','15','Lägg ihop talen.','Dela 7 i 2 och 5. 8 + 2 blir 10. Lägg till 5 så får du 15.'),
('matte-32-p8','Hur mycket är 9 + 9?','18','Lägg ihop talen.','Dela 9 i 1 och 8. 9 + 1 blir 10. Lägg till 8 så får du 18.'),
('matte-32-p9','Hur mycket är 10 + 3?','13','Lägg ihop talen.','Börja på 10 och räkna 3 steg framåt. Då hamnar du på 13. Alltså är 10 + 3 = 13.'),
('matte-32-p10','Hur mycket är 11 + 5?','16','Lägg ihop talen.','Börja på 11 och räkna 5 steg framåt. Då hamnar du på 16. Alltså är 11 + 5 = 16.'),
('matte-33-p1','Vad är 3 + 2?','5','Addera talen.','Börja på 3 och räkna 2 steg framåt. Då hamnar du på 5. Alltså är 3 + 2 = 5.'),
('matte-g5-mirror-17-p-1','Hur mycket är 2 + 3?','5','Lägg ihop talen.','Börja på 2 och räkna 3 steg framåt. Då hamnar du på 5. Alltså är 2 + 3 = 5.'),
('matte-g5-mirror-17-p-2','Hur mycket är 3 + 5?','8','Lägg ihop talen.','Börja på 3 och räkna 5 steg framåt. Då hamnar du på 8. Alltså är 3 + 5 = 8.'),
('matte-g5-mirror-17-p-3','Hur mycket är 4 + 7?','11','Lägg ihop talen.','Dela 7 i 6 och 1. 4 + 6 blir 10. Lägg till 1 så får du 11.'),
('matte-g5-mirror-17-p-4','Hur mycket är 5 + 9?','14','Lägg ihop talen.','Dela 9 i 5 och 4. 5 + 5 blir 10. Lägg till 4 så får du 14.'),
('matte-g5-mirror-17-p-5','Hur mycket är 6 + 3?','9','Lägg ihop talen.','Börja på 6 och räkna 3 steg framåt. Då hamnar du på 9. Alltså är 6 + 3 = 9.'),
('matte-g5-mirror-17-p-6','Hur mycket är 7 + 5?','12','Lägg ihop talen.','Dela 5 i 3 och 2. 7 + 3 blir 10. Lägg till 2 så får du 12.'),
('matte-g5-mirror-17-p-7','Hur mycket är 8 + 7?','15','Lägg ihop talen.','Dela 7 i 2 och 5. 8 + 2 blir 10. Lägg till 5 så får du 15.'),
('matte-g5-mirror-17-p-8','Hur mycket är 9 + 9?','18','Lägg ihop talen.','Dela 9 i 1 och 8. 9 + 1 blir 10. Lägg till 8 så får du 18.'),
('matte-g5-mirror-17-p-9','Hur mycket är 10 + 3?','13','Lägg ihop talen.','Börja på 10 och räkna 3 steg framåt. Då hamnar du på 13. Alltså är 10 + 3 = 13.'),
('matte-g5-mirror-17-p-10','Hur mycket är 11 + 5?','16','Lägg ihop talen.','Börja på 11 och räkna 5 steg framåt. Då hamnar du på 16. Alltså är 11 + 5 = 16.'),
('matte-g5-mirror-18-p-1','Vad är 3 + 2?','5','Addera talen.','Börja på 3 och räkna 2 steg framåt. Då hamnar du på 5. Alltså är 3 + 2 = 5.'),
('de-3-p10','Vad betyder ”zehn”?','Tio','Zehn betyder tio.','Zehn är talet 10. Repetera talföljden: neun (9), zehn (10), elf (11).'),
('de-3-p2','Vad betyder ”zwei”?','Två','Zwei betyder två.','Zwei är talet 2. Repetera talföljden: eins (1), zwei (2), drei (3).'),
('de-3-p3','Vilket tal betyder ”drei”?','Tre','Drei betyder tre.','Drei är talet 3. Repetera talföljden: zwei (2), drei (3), vier (4).'),
('de-3-p4','Vad betyder ”vier”?','Fyra','Vier betyder fyra.','Vier är talet 4. Repetera talföljden: drei (3), vier (4), fünf (5).'),
('de-3-p5','Vilket tal är ”fünf”?','Fem','Fünf betyder fem.','Fünf är talet 5. Repetera talföljden: vier (4), fünf (5), sechs (6).'),
('de-3-p6','Vad betyder ”sechs”?','Sex','Sechs betyder sex.','Sechs är talet 6. Repetera talföljden: fünf (5), sechs (6), sieben (7).'),
('de-3-p7','Vilket tal betyder ”sieben”?','Sju','Sieben betyder sju.','Sieben är talet 7. Repetera talföljden: sechs (6), sieben (7), acht (8).'),
('de-3-p8','Vad betyder ”acht”?','Åtta','Acht betyder åtta.','Acht är talet 8. Repetera talföljden: sieben (7), acht (8), neun (9).'),
('de-3-p9','Vilket tal är ”neun”?','Nio','Neun betyder nio.','Neun är talet 9. Repetera talföljden: acht (8), neun (9), zehn (10).'),
('fr-10-p2','Vad betyder ”mardi”?','Tisdag','Mardi betyder tisdag.','Mardi är tisdag, dagen efter lundi (måndag) och före mercredi (onsdag).'),
('fr-10-p3','Vilken dag är ”mercredi”?','Onsdag','Mercredi betyder onsdag.','Mercredi är onsdag. Den kommer efter mardi (tisdag) och före jeudi (torsdag).'),
('fr-10-p4','Vad betyder ”jeudi”?','Torsdag','Jeudi betyder torsdag.','Jeudi är torsdag, mellan mercredi (onsdag) och vendredi (fredag).'),
('fr-10-p5','Vilken veckodag är ”vendredi”?','Fredag','Vendredi betyder fredag.','Vendredi är fredag, dagen före samedi (lördag). På franska skrivs veckodagar normalt med liten bokstav.'),
('fr-10-p6','Vad betyder ”samedi”?','Lördag','Samedi betyder lördag.','Samedi är lördag. Helgen heter le week-end och omfattar samedi och dimanche.'),
('fr-10-p7','Vilken dag betyder ”dimanche”?','Söndag','Dimanche betyder söndag.','Dimanche är söndag, dagen efter samedi (lördag) och före lundi (måndag).'),
('fr-10-p8','Vad betyder ”aujourd''hui”?','Idag','Aujourd''hui betyder idag.','Aujourd''hui betyder idag. Aujourd''hui, il fait beau betyder Idag är det fint väder.'),
('fr-3-p10','Vilket tal betyder ”dix”?','Tio','Dix betyder tio.','Dix är talet 10. Repetera talföljden: neuf (9), dix (10), onze (11).'),
('fr-3-p2','Vilket tal betyder ”deux”?','Två','Deux betyder två.','Deux är talet 2. Repetera talföljden: un (1), deux (2), trois (3).'),
('fr-3-p3','Vad betyder ”trois”?','Tre','Trois betyder tre.','Trois är talet 3. Repetera talföljden: deux (2), trois (3), quatre (4).'),
('fr-3-p4','Vilket franskt ord betyder fyra?','Quatre','Quatre betyder fyra.','Quatre är talet 4. Repetera talföljden: trois (3), quatre (4), cinq (5).'),
('fr-3-p5','Vad betyder ”cinq”?','Fem','Cinq betyder fem.','Cinq är talet 5. Repetera talföljden: quatre (4), cinq (5), six (6).'),
('fr-3-p6','Vilket tal är ”six”?','Sex','Six betyder sex.','Six är talet 6. Repetera talföljden: cinq (5), six (6), sept (7).'),
('fr-3-p7','Vad betyder ”sept”?','Sju','Sept betyder sju.','Sept är talet 7. Repetera talföljden: six (6), sept (7), huit (8).'),
('fr-3-p8','Vilket franskt ord betyder åtta?','Huit','Huit betyder åtta.','Huit är talet 8. Repetera talföljden: sept (7), huit (8), neuf (9).'),
('fr-4-p1','Vilken färg betyder ”rouge”?','Röd','Rouge betyder röd.','Rouge betyder röd. Une pomme rouge är ett rött äpple; ordet rouge har samma form här oavsett genus.'),
('fr-4-p4','Vad betyder ”jaune”?','Gul','Jaune betyder gul.','Jaune betyder gul. Un citron jaune är en gul citron. Adjektivet står här efter substantivet.'),
('fr-6-p10','Vad betyder verbet ”lire”?','Läsa','Lire betyder läsa.','Lire betyder läsa. Je lis un livre betyder Jag läser en bok; lis är formen med je.'),
('fr-6-p9','Vad betyder verbet ”écouter”?','Lyssna','Écouter betyder lyssna.','Écouter betyder lyssna på. J''écoute de la musique betyder Jag lyssnar på musik.'),
('franska-extra-223-1-4-0','Vad betyder ”Bienvenue”?','Välkommen','Bienvenue betyder välkommen.','Bienvenue betyder välkommen. Du kan säga Bienvenue à Paris!, alltså Välkommen till Paris!'),
('franska-extra-223-3-1-0','Vad betyder ”seize”?','sexton','seize betyder sexton.','Seize är talet 16. Repetera talföljden: quinze (15), seize (16), dix-sept (17).'),
('franska-extra-223-3-1-1-r46','Hur skrivs talet 11 på franska?','onze','Onze är elva.','Onze är talet 11. Repetera talföljden: dix (10), onze (11), douze (12).'),
('franska-extra-223-3-2-0','Vad betyder ”dix-sept”?','sjutton','dix-sept betyder sjutton.','Dix-sept är talet 17. Repetera talföljden: seize (16), dix-sept (17), dix-huit (18). Här bildas talet med dix (10) och sept (7).'),
('franska-extra-223-3-2-1-r46','Vilket franskt tal är 12?','douze','Douze är tolv.','Douze är talet 12. Repetera talföljden: onze (11), douze (12), treize (13).'),
('franska-extra-223-3-3-0','Vad betyder ”dix-huit”?','arton','dix-huit betyder arton.','Dix-huit är talet 18. Repetera talföljden: dix-sept (17), dix-huit (18), dix-neuf (19). Här bildas talet med dix (10) och huit (8).'),
('franska-extra-223-3-3-1-r46','Vad betyder ”treize”?','Tretton','Treize är tretton.','Treize är talet 13. Repetera talföljden: douze (12), treize (13), quatorze (14).'),
('franska-extra-223-3-4-0','Vad betyder ”dix-neuf”?','nitton','dix-neuf betyder nitton.','Dix-neuf är talet 19. Repetera talföljden: dix-huit (18), dix-neuf (19), vingt (20). Här bildas talet med dix (10) och neuf (9).'),
('franska-extra-223-3-4-1-r46','Du ser priset 14 euro. Vilket är talet på franska?','quatorze','Quatorze betyder fjorton.','Quatorze är talet 14. Repetera talföljden: treize (13), quatorze (14), quinze (15).'),
('franska-extra-223-3-5-0','Vad betyder ”vingt”?','tjugo','vingt betyder tjugo.','Vingt är talet 20. Repetera talföljden: dix-neuf (19), vingt (20), vingt-et-un (21).'),
('franska-extra-223-3-5-1-r46','Hur skrivs talet 15 på franska?','quinze','Quinze betyder femton.','Quinze är talet 15. Repetera talföljden: quatorze (14), quinze (15), seize (16).'),
('tyska-extra-223-3-1-0','Vad betyder ”sechzehn”?','sexton','sechzehn betyder sexton.','Sechzehn är talet 16. Repetera talföljden: fünfzehn (15), sechzehn (16), siebzehn (17). Observera den förkortade stammen före -zehn.'),
('tyska-extra-223-3-1-1-r46','Hur skrivs talet 11 på tyska?','elf','Elf är elva.','Elf är talet 11. Repetera talföljden: zehn (10), elf (11), zwölf (12).'),
('tyska-extra-223-3-2-0','Vad betyder ”siebzehn”?','sjutton','siebzehn betyder sjutton.','Siebzehn är talet 17. Repetera talföljden: sechzehn (16), siebzehn (17), achtzehn (18). Observera den förkortade stammen före -zehn.'),
('tyska-extra-223-3-2-1-r46','Vilket tyskt tal är 12?','zwölf','Zwölf betyder tolv.','Zwölf är talet 12. Repetera talföljden: elf (11), zwölf (12), dreizehn (13).'),
('tyska-extra-223-3-3-0','Vad betyder ”achtzehn”?','arton','achtzehn betyder arton.','Achtzehn är talet 18. Repetera talföljden: siebzehn (17), achtzehn (18), neunzehn (19). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-3-1-r46','Vad betyder ”dreizehn”?','Tretton','Dreizehn betyder tretton.','Dreizehn är talet 13. Repetera talföljden: zwölf (12), dreizehn (13), vierzehn (14). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-4-0','Vad betyder ”neunzehn”?','nitton','neunzehn betyder nitton.','Neunzehn är talet 19. Repetera talföljden: achtzehn (18), neunzehn (19), zwanzig (20). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-4-1-r46','Du ser priset 14 euro. Vilket är talet på tyska?','vierzehn','Vierzehn är fjorton.','Vierzehn är talet 14. Repetera talföljden: dreizehn (13), vierzehn (14), fünfzehn (15). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('tyska-extra-223-3-5-0','Vad betyder ”zwanzig”?','tjugo','zwanzig betyder tjugo.','Zwanzig är talet 20. Repetera talföljden: neunzehn (19), zwanzig (20), einundzwanzig (21).'),
('tyska-extra-223-3-5-1-r46','Hur skrivs talet 15 på tyska?','fünfzehn','Fünfzehn betyder femton.','Fünfzehn är talet 15. Repetera talföljden: vierzehn (14), fünfzehn (15), sechzehn (16). Ändelsen -zehn visar att talet ligger mellan 13 och 19.'),
('de-1-p7','Vad betyder ”Danke”?','Tack','Danke betyder tack.','Danke betyder tack. Du kan svara Danke schön när någon hjälper dig; Bitte kan betyda varsågod.'),
('de-10-p10','Vad betyder ”gestern”?','Igår','Gestern betyder igår.','Gestern betyder igår. Gestern war ich zu Hause betyder Igår var jag hemma.'),
('de-10-p2','Vad betyder ”Dienstag”?','Tisdag','Dienstag betyder tisdag.','Dienstag är tisdag, dagen efter Montag (måndag) och före Mittwoch (onsdag).'),
('de-10-p3','Vilken dag är ”Mittwoch”?','Onsdag','Mittwoch betyder onsdag.','Mittwoch är onsdag. Mitt och Woche hör ihop med veckans mitt.'),
('de-10-p4','Vad betyder ”Donnerstag”?','Torsdag','Donnerstag betyder torsdag.','Donnerstag är torsdag, mellan Mittwoch (onsdag) och Freitag (fredag).'),
('de-10-p5','Vilken veckodag är ”Freitag”?','Fredag','Freitag betyder fredag.','Freitag är fredag, dagen före Samstag (lördag). Veckodagar skrivs med stor bokstav på tyska.'),
('de-10-p6','Vad betyder ”Samstag”?','Lördag','Samstag betyder lördag.','Samstag är lördag. Das Wochenende omfattar Samstag och Sonntag.'),
('de-10-p7','Vilken dag betyder ”Sonntag”?','Söndag','Sonntag betyder söndag.','Sonntag är söndag, dagen efter Samstag (lördag) och före Montag (måndag).'),
('de-10-p8','Vad betyder ”heute”?','Idag','Heute betyder idag.','Heute betyder idag. Heute ist Montag betyder Idag är det måndag.'),
('de-11-p10','Vad betyder ”aber”?','Men','Aber betyder men.','Aber betyder men och binder ihop motsatser: Ich bin müde, aber ich lerne (Jag är trött, men jag lär mig).'),
('de-12-p2','Vad betyder ”auf”?','På','Auf betyder på.','Auf betyder på, som i Das Buch liegt auf dem Tisch: Boken ligger på bordet.'),
('de-12-p3','Vad betyder ”unter”?','Under','Unter betyder under.','Unter betyder under. Die Katze ist unter dem Tisch betyder Katten är under bordet.'),
('de-12-p5','Vad betyder ”hinter”?','Bakom','Hinter betyder bakom.','Hinter betyder bakom. Hinter dem Haus betyder bakom huset.'),
('de-12-p6','Vad betyder ”neben”?','Bredvid','Neben betyder bredvid.','Neben betyder bredvid. Neben der Tür betyder bredvid dörren.'),
('de-12-p7','Vad betyder ”zwischen”?','Mellan','Zwischen betyder mellan.','Zwischen betyder mellan. Zwischen zwei Häusern betyder mellan två hus.'),
('de-4-p1','Vilken färg betyder ”rot”?','Röd','Rot betyder röd.','Rot betyder röd. Die Tomate ist rot betyder Tomaten är röd.'),
('de-4-p10','Vad betyder ”grau”?','Grå','Grau betyder grå.','Grau betyder grå. Der Himmel ist grau betyder Himlen är grå.'),
('de-4-p2','Vad betyder ”blau”?','Blå','Blau betyder blå.','Blau betyder blå. Der Himmel ist blau betyder Himlen är blå.'),
('de-4-p3','Vilken färg är ”grün”?','Grön','Grün betyder grön.','Grün betyder grön. Das Gras ist grün betyder Gräset är grönt. Lägg märke till ü.'),
('de-4-p4','Vad betyder ”gelb”?','Gul','Gelb betyder gul.','Gelb betyder gul. Die Banane ist gelb betyder Bananen är gul.'),
('de-4-p5','Vilken färg betyder ”schwarz”?','Svart','Schwarz betyder svart.','Schwarz betyder svart. Die Katze ist schwarz betyder Katten är svart.'),
('de-4-p6','Vad betyder ”weiß”?','Vit','Weiß betyder vit.','Weiß betyder vit. Der Schnee ist weiß betyder Snön är vit. Lägg märke till bokstaven ß.'),
('de-6-p10','Vad betyder verbet ”schreiben”?','Skriva','Schreiben betyder skriva.','Schreiben betyder skriva. Ich schreibe einen Brief betyder Jag skriver ett brev.'),
('de-6-p9','Vad betyder verbet ”lesen”?','Läsa','Lesen betyder läsa.','Lesen betyder läsa. Ich lese ein Buch betyder Jag läser en bok; lese är formen med ich.'),
('fr-10-p10','Vad betyder ”hier”?','Igår','Hier betyder igår.','Hier betyder igår. Hier, j''étais à l''école betyder Igår var jag i skolan.'),
('fr-10-p9','Vad betyder ”demain” som tidsord?','Imorgon','Demain betyder imorgon.','Demain betyder imorgon. À demain! betyder Vi ses imorgon!'),
('fr-11-p10','Vad betyder ”mais”?','Men','Mais betyder men.','Mais betyder men och binder ihop två tankar som kontrasterar: Je suis fatigué, mais je travaille (Jag är trött, men jag arbetar).'),
('fr-12-p2','Vad betyder ”sur”?','På','Sur betyder på.','Sur betyder på, till exempel Le livre est sur la table: Boken ligger på bordet.'),
('fr-12-p3','Vad betyder ”sous”?','Under','Sous betyder under.','Sous betyder under. Le chat est sous la chaise betyder Katten är under stolen.'),
('fr-12-p4','Vad betyder ”devant”?','Framför','Devant betyder framför.','Devant betyder framför. Je suis devant la maison betyder Jag är framför huset.'),
('fr-12-p5','Vad betyder ”derrière”?','Bakom','Derrière betyder bakom.','Derrière betyder bakom. Le chien est derrière la porte betyder Hunden är bakom dörren.'),
('fr-12-p7','Vad betyder ”entre”?','Mellan','Entre betyder mellan.','Entre betyder mellan. Entre deux maisons betyder mellan två hus.'),
('franska-extra-223-12-2-1-r46','Vad betyder ”Le chat est sous la table”?','Katten är under bordet','Sous betyder under.','Le chat är katten, est är är, sous betyder under och la table är bordet. Hela meningen blir Katten är under bordet.'),
('tyska-extra-223-12-1-0','Vad betyder ”oberhalb”?','ovanför','oberhalb betyder ovanför.','Oberhalb betyder ovanför, till exempel oberhalb der Stadt: ovanför staden. Motsatsen är unterhalb.'),
('tyska-extra-223-12-2-0','Vad betyder ”unterhalb”?','nedanför','unterhalb betyder nedanför.','Unterhalb betyder nedanför, till exempel unterhalb der Brücke: nedanför bron. Motsatsen är oberhalb.'),
('tyska-extra-223-12-5-0','Vad betyder ”gegenüber”?','mittemot','gegenüber betyder mittemot.','Gegenüber betyder mittemot. Gegenüber dem Bahnhof betyder mittemot stationen.'),
('tyska-extra-223-4-3-0','Vad betyder ”braun”?','brun','braun betyder brun.','Braun betyder brun. Der Hund ist braun betyder Hunden är brun.'),
('tyska-extra-223-9-1-1-r46','Vad betyder ”das Badezimmer”?','Badrummet','Badezimmer betyder badrum.','Das Badezimmer är badrummet. Bad betyder bad och Zimmer betyder rum. Tyska substantiv skrivs med stor bokstav.'),
('tyska-extra-223-9-2-1-r46','Hur säger man ”vardagsrummet” på tyska?','das Wohnzimmer','Wohnzimmer betyder vardagsrum.','Das Wohnzimmer betyder vardagsrummet. Zimmer betyder rum och wohnen betyder bo. Kom ihåg artikeln das.'),
('adult-allmanbildning-04-q10','Vem lade fram en modell med naturligt urval i Om arternas uppkomst?','Charles Darwin','Boken publicerades 1859.','Darwin beskrev naturligt urval i Om arternas uppkomst (1859). Ärftliga variationer som gynnar överlevnad och fortplantning kan bli vanligare över generationer.'),
('adult-allmanbildning-06-q07-r472','Vad är allitteration?','Upprepning av inledande ljud','Exempelvis ”vinden viner”.','Allitteration innebär att närliggande ord börjar med samma eller liknande ljud, som vinden viner. Det skiljer sig från slutrim, där ordens slutljud liknar varandra.'),
('adult-allmanbildning-08-q08','Vad är en krypterad datas huvudsakliga egenskap?','Innehållet görs oläsbart utan lämplig nyckel','Kryptering skyddar konfidentialitet.','Kryptering omvandlar läsbar klartext till chiffertext med hjälp av en algoritm och nyckel. En behörig mottagare med rätt nyckel kan återställa innehållet.'),
('adult-allmanbildning-10-q01','Vad är amortering?','Återbetalning av kapitalbelopp','Amortering minskar skulden.','Amortering är återbetalning av själva lånebeloppet, till skillnad från ränta som är kostnaden för lånet. Om du amorterar 1 000 kr minskar skulden med 1 000 kr.'),
('adult-allmanbildning-10-q05','Vad är en resultaträkning?','Sammanställning av intäkter och kostnader under en period','Skillnaden ger resultatet.','Resultaträkningen visar intäkter och kostnader under en period och hur skillnaden ger vinst eller förlust. Balansräkningen visar däremot tillgångar, skulder och eget kapital vid en viss tidpunkt.'),
('adult-allmanbildning-11-q06-r472','Vilken institution delar ut Nobelpriset i litteratur?','Svenska Akademien','Akademien utser litteraturpristagaren.','Svenska Akademien utser Nobelpristagaren i litteratur. Det är en annan prisutdelande institution än Kungliga Vetenskapsakademien, som utser pristagare i fysik och kemi.'),
('adult-allmanbildning-11-q10-r472','Vilken svensk arkitekt är känd för Stockholms stadshus?','Ragnar Östberg','Stadshuset invigdes 1923.','Ragnar Östberg var ansvarig arkitekt för Stockholms stadshus, som invigdes 1923. Byggnadens torn och läge vid vattnet är utmärkande delar av hans förslag.'),
('adult-allmanbildning-12-q05','Vad innebär härdning av stål i metallurgisk mening?','Värmebehandling som kan höja hårdheten genom förändrad mikrostruktur','Processen påverkar materialegenskaperna.','Vid konventionell härdning av lämpliga stål värms materialet och kyls så att mikrostrukturen förändras, ofta till hård martensit. Efterföljande anlöpning kan förbättra segheten.'),
('adult-biologi-06-q09-r472','Vilken grupp av mikroorganismer omfattar jäst och mögel?','Svampar','Svampar är eukaryoter.','Jäst och mögel hör till svampriket och har celler med cellkärna. Jäst är oftast encellig, medan mögelsvampar vanligen växer som trådar, hyfer.'),
('adult-engelska-11-q02','Choose: The woman ___ car was damaged contacted the company.','whose','Whose expresses possession.','Whose är den relativa formen som anger ägande: the woman whose car was damaged, kvinnan vars bil skadades. Who syftar på personen, medan which normalt syftar på en sak.'),
('adult-kemi-04-q06-a50','Vad händer normalt med pH när en stark syra späds med vatten?','Det stiger mot neutralt pH','Utspädning minskar oxoniumjonkoncentrationen.','När en stark syra späds minskar normalt oxoniumjonernas koncentration. Eftersom pH är den negativa logaritmen av vätejonaktiviteten stiger pH mot det neutrala värdet.'),
('adult-kemi-05-q01','Vad innebär oxidation i modern elektrokemi?','Avgivande av elektroner','Oxidationstalet ökar.','Vid oxidation avges elektroner och oxidationstalet ökar. Exempel: Zn → Zn²⁺ + 2e⁻. Elektronerna kan tas upp av ett annat ämne som då reduceras.'),
('adult-kemi-05-q02','Vad innebär reduktion?','Upptagande av elektroner','Oxidationstalet minskar.','Vid reduktion tas elektroner upp och oxidationstalet minskar. Exempel: Cu²⁺ + 2e⁻ → Cu. En oxidation och en reduktion sker tillsammans i en redoxreaktion.'),
('adult-kemi-05-q05','Vad är en elektrolyt?','Medium med rörliga joner','Joner transporterar laddning.','En elektrolyt innehåller rörliga joner som kan transportera elektrisk laddning, till exempel en saltlösning. Elektronerna transporteras däremot i den yttre metalliska ledaren.'),
('adult-kemi-06-q02-r472','Vilken funktionell grupp innefattar karboxylsyror?','Karboxylgrupp','Gruppen skrivs COOH.','Karboxylgruppen skrivs –COOH och består av en karbonylgrupp och en hydroxylgrupp på samma kolatom. Den kan avge en proton och bilda en karboxylatjon.'),
('mil-252-engelska-4-03','Vilket ordval är korrekt: ”The evidence is ___ to establish causation.”?','insufficient','Insufficient betyder otillräcklig.','Insufficient betyder otillräcklig. Meningen säger att bevisningen inte räcker för att fastställa orsakssamband. Sufficient skulle betyda att den räcker.'),
('mil-252-fysik-5-03','En fotons våglängd halveras i vakuum. Hur ändras fotonens rörelsemängd?','Den fördubblas','p = h/λ.','Fotonens rörelsemängd är p = h/λ, där h är Plancks konstant och λ våglängden. När λ halveras fördubblas kvoten och därmed rörelsemängden.'),
('mil-253-engelska-4-02','Vilket ord är närmast motsatsen till ”meticulous”?','Careless','Careless betyder vårdslös.','Meticulous betyder mycket noggrann, medan careless betyder slarvig eller vårdslös. Orden beskriver motsatta sätt att utföra en uppgift.'),
('mil-253-fysik-3-04','Vad händer med vattnets tryck vid botten av en behållare om vattenhöjden fördubblas men ytans övertryck är noll?','Övertrycket fördubblas','p = ρgh.','Det hydrostatiska övertrycket är ρgh, där ρ är densiteten, g tyngdaccelerationen och h vattendjupet. Om densiteten och g är konstanta ger dubblerad höjd dubbelt övertryck.'),
('mil-253-logik-4-04','En mängd S har 4 olika element. Hur många delmängder innehåller exakt två element?','6','C(4,2) = 6.','Du kan välja det första elementet på fyra sätt och det andra på tre sätt. Varje oordnat par räknas två gånger, så 4 × 3 / 2 = 6.'),
('mil-253-matte-3-04','En cylinder har dubbelt så stor radie men halva höjden som en annan. Hur förhåller sig volymerna?','Den första har dubbla volymen','π(2r)²(h/2) = 2πr²h.','Cylinderns volym är πr²h. Dubblerad radie ger fyra gånger basarean, medan halverad höjd ger faktorn 1/2. Totalt 4 × 1/2 = 2 gånger volymen.'),
('mil-255-historia-4-02','Vilket av följande årtal förknippas med den amerikanska självständighetsförklaringen?','1776','Självständighetsförklaringen antogs 1776.','Självständighetsförklaringen antogs 1776 och förklarade de tretton koloniernas självständighet från Storbritannien. USA:s konstitution tillkom senare, 1787.')
)
update aa_league.weekly_pool c set explanation=e.new_explanation
from edits e where c.id=e.id and c.prompt=e.prompt and c.answer=e.answer and c.explanation=e.old_explanation
and not exists(select 1 from aa_league.weekly_rounds r where c.id=any(r.question_ids));
