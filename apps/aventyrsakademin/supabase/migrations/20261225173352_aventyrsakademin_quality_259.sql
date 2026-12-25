begin;
-- 2.59 release candidate: execute atomically only after release gate.
do $preflight$
begin
 if md5((select prosrc from pg_proc where oid='aa_league.duel_pick(uuid,integer,integer,text)'::regprocedure))<>'0d65cc1f531219c0172ae3636241d02e'
 or md5((select prosrc from pg_proc where oid='aa_private.fm_api(text,jsonb)'::regprocedure))<>'39a3af65887f666f605bc4fdeccd0b85'
 or md5((select prosrc from pg_proc where oid='aa_league.weekly_question_ids(date)'::regprocedure))<>'8dbf093fd148cdf89d5d982f80b1b54f'
 or md5((select prosrc from pg_proc where oid='aa_private.aa_claim_diagnostic(text,text,text,jsonb)'::regprocedure))<>'ba2abcb11db59c2cf17825784625f79c'
 then raise exception 'Unexpected pre-release RPC version';end if;
 if (select count(*) from aa_league.questions)<>1778 or (select count(*) from aa_league.weekly_pool)<>1778
 or (select count(*) from aa_league.duel_catalog)<>1628 or (select count(*) from aa_league.millionaire_catalog)<>1628
 or (select count(*) from aa_private.fm_catalog)<>3530 then raise exception 'Unexpected pre-release catalog size';end if;
end $preflight$;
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

-- 2.59 draft child-wallet revision. Execute only after CI and compatible client release preparation.
-- Must run inside a single transaction. 2.36 and 2.46 stay immutable.
create temporary table quality_child_edits_259(
 subject text,grade smallint,old_id text,new_id text,old_key text,old_answer text,old_options text[],new_key text,new_answer text,new_options text[],
 primary key(subject,grade,old_id),unique(subject,grade,new_id)
) on commit drop;
insert into quality_child_edits_259 values
('svenska',6,'svenska-16-p4','svenska-16-p4-r259','vad är syftet med att ange källor i en faktatext','Att visa var uppgifterna kommer ifrån så de kan kontrolleras',array['Att göra texten längre','Att visa var uppgifterna kommer ifrån så de kan kontrolleras','Att dölja författaren','Att göra åsikter till fakta'],'vad är syftet med att ange källor i en faktatext','Att visa var uppgifterna kommer ifrån så de kan kontrolleras',array['Att visa vilka ord som är svåra så de kan förklaras','Att visa var uppgifterna kommer ifrån så de kan kontrolleras','Att visa vilken del av texten som är tänkt som inledning','Att visa vilken personlig åsikt författaren vill övertyga om']),
('svenska',6,'svenska-30-p10','svenska-30-p10-r259','en elev säger alla tycker att vi ska byta matsedel vilken följdfråga hjälper gruppen att granska argumentet','Hur vet vi att alla håller med, och har vi frågat olika elever?',array['Hur vet vi att alla håller med, och har vi frågat olika elever?','Vad har du för skostorlek?','Var köpte du din penna?','Vilken färg har tavlan?'],'en elev säger alla tycker att vi ska byta matsedel vilken följdfråga hjälper gruppen att granska argumentet','Hur vet vi att alla håller med, och har vi frågat olika elever?',array['Hur vet vi att alla håller med, och har vi frågat olika elever?','Hur länge har vi haft den nuvarande matsedeln och när ändrades den?','Vilka maträtter skulle vi vilja lägga till på den nya matsedeln?','Hur skulle vi kunna presentera vårt förslag för skolans kök?']),
('engelska',5,'engelska-24-p7-r29','engelska-24-p7-r29-r259','which reply best answers why are you learning english','Because I want to talk to people in other countries.',array['At half past three.','In the school library.','Because I want to talk to people in other countries.','Two books, please.'],'which reply best answers why are you learning english','Because I want to talk to people in other countries.',array['I practise with my classmates every Tuesday afternoon.','I have studied English for about three years now.','Because I want to talk to people in other countries.','I usually work on my English in the school library.']),
('geografi',3,'geografi-3-p5','geografi-3-p5-r259','vad är skillnaden mellan kartans titel och teckenförklaring','Titeln berättar vad kartan handlar om; teckenförklaringen visar symbolernas betydelse',array['Titeln berättar vad kartan handlar om; teckenförklaringen visar symbolernas betydelse','De betyder exakt samma sak','Titeln visar alltid skalan','Teckenförklaringen visar bara norr'],'vad är skillnaden mellan kartans titel och teckenförklaring','Titeln berättar vad kartan handlar om; teckenförklaringen visar symbolernas betydelse',array['Titeln berättar vad kartan handlar om; teckenförklaringen visar symbolernas betydelse','Titeln visar symbolernas betydelse; teckenförklaringen visar kartans skala.','Titeln visar kartans väderstreck; teckenförklaringen visar vilket område den täcker.','Titeln visar kartans avstånd; teckenförklaringen visar vilka årtal den gäller.']),
('geografi',3,'geografi-23-p1','geografi-23-p1-r259','vad är skillnaden mellan väder och klimat','Väder är kortsiktigt; klimat beskriver mönster över lång tid',array['Väder är kortsiktigt; klimat beskriver mönster över lång tid','De betyder samma sak','Klimat ändras varje minut','Väder beskriver bara vind'],'vad är skillnaden mellan väder och klimat','Väder är kortsiktigt; klimat beskriver mönster över lång tid',array['Väder är kortsiktigt; klimat beskriver mönster över lång tid','Väder beskriver mönster över lång tid; klimat beskriver vad som händer just nu.','Väder beskriver enbart nederbörd; klimat beskriver enbart temperatur.','Väder gäller bara städer; klimat gäller bara stora hav och kontinenter.']),
('geografi',6,'geografi-6-p1','geografi-6-p1-r259','vad betyder ett samhälles sårbarhet inför en naturfara','Hur lätt samhället kan drabbas och hur svårt det är att hantera följderna',array['Hur lätt samhället kan drabbas och hur svårt det är att hantera följderna','Hur många kartor samhället äger','Hur långt landet är från ekvatorn','Hur många berg som finns'],'vad betyder ett samhälles sårbarhet inför en naturfara','Hur lätt samhället kan drabbas och hur svårt det är att hantera följderna',array['Hur lätt samhället kan drabbas och hur svårt det är att hantera följderna','Hur sannolikt det är att själva naturfenomenet uppstår på en viss plats.','Hur stor den totala befolkningen är oberoende av var människorna bor.','Hur stark naturhändelsen blir oberoende av människors möjligheter att skydda sig.']),
('geografi',6,'geografi-6-p4','geografi-6-p4-r259','vad är skillnaden mellan naturfara och katastrof','En naturfara kan orsaka skada; katastrof beskriver mycket allvarliga följder för människor och samhällen',array['En naturfara kan orsaka skada; katastrof beskriver mycket allvarliga följder för människor och samhällen','De betyder alltid exakt samma sak','En katastrof är alltid ofarlig','En naturfara kan aldrig förutses'],'vad är skillnaden mellan naturfara och katastrof','En naturfara kan orsaka skada; katastrof beskriver mycket allvarliga följder för människor och samhällen',array['En naturfara kan orsaka skada; katastrof beskriver mycket allvarliga följder för människor och samhällen','En naturfara beskriver redan inträffade skador; en katastrof beskriver enbart risken för framtida skador.','En naturfara kan bara drabba obebodda områden; en katastrof kan bara drabba städer.','En naturfara är alltid långsam; en katastrof är alltid plötslig, oavsett vilka följder den får.']),
('geografi',6,'geografi-7-p2','geografi-7-p2-r259','vad innebär hållbar utveckling','Att möta dagens behov utan att försämra framtida generationers möjligheter',array['Att använda alla resurser snabbt','Att bara tänka på pengar','Att stoppa allt jordbruk','Att möta dagens behov utan att försämra framtida generationers möjligheter'],'vad innebär hållbar utveckling','Att möta dagens behov utan att försämra framtida generationers möjligheter',array['Att prioritera dagens ekonomiska tillväxt utan att väga in miljöns framtida tillstånd.','Att bevara naturresurser genom att bortse från människors grundläggande behov.','Att lösa framtidens problem genom att skjuta upp dagens sociala och miljömässiga beslut.','Att möta dagens behov utan att försämra framtida generationers möjligheter']),
('geografi',5,'geografi-13-p5','geografi-13-p5-r259','vad visar en tematisk karta','Ett särskilt tema, till exempel nederbörd eller befolkning',array['Endast nationsflaggor','Alla detaljer samtidigt','Ett särskilt tema, till exempel nederbörd eller befolkning','Bara vägar'],'vad visar en tematisk karta','Ett särskilt tema, till exempel nederbörd eller befolkning',array['Hur man hittar den kortaste vägen mellan två valfria adresser.','Hur kartbladet är tillverkat och vilket papper som använts.','Ett särskilt tema, till exempel nederbörd eller befolkning','Hur alla kartor i en kartbok är ordnade efter sidnummer.']),
('historia',5,'historia-14-p5','historia-14-p5-r259','varför är det ofta svårt att förklara en stor historisk händelse med bara en orsak','Historiska händelser påverkas ofta av flera samverkande faktorer',array['Historiska händelser påverkas ofta av flera samverkande faktorer','Det finns aldrig orsaker','Alla källor visar samma sak','Händelser sker bara av slump'],'varför är det ofta svårt att förklara en stor historisk händelse med bara en orsak','Historiska händelser påverkas ofta av flera samverkande faktorer',array['Historiska händelser påverkas ofta av flera samverkande faktorer','Den händelse som ligger närmast i tid är alltid den verkliga orsaken.','Den mest kända personens beslut är alltid tillräckligt för att förklara händelsen.','Den första bevarade källan ger alltid en fullständig förklaring.']),
('historia',5,'historia-block-14-d4-r31','historia-block-14-d4-r31-r259','en kyrkbok visar att en familj flyttade 1887 vad behöver du mer för att förstå varför','Källor som berättar om familjens omständigheter',array['Bara samma årtal igen','Källor som berättar om familjens omständigheter','Ett modernt gatunamn','En karta utan datum'],'en kyrkbok visar att en familj flyttade 1887 vad behöver du mer för att förstå varför','Källor som berättar om familjens omständigheter',array['En annan kyrkbok som bara återger samma flyttdatum.','Källor som berättar om familjens omständigheter','En karta som enbart visar avståndet mellan de två orterna.','En lista över vilka veckodagar som inföll under året 1887.']),
('historia',3,'historia-13-p1','historia-13-p1-r259','vad betyder generation','En grupp människor födda ungefär under samma tidsperiod',array['En grupp människor födda ungefär under samma tidsperiod','En sorts gammal byggnad','En handelsvara','En tidslinje över kungar'],'vad betyder generation','En grupp människor födda ungefär under samma tidsperiod',array['En grupp människor födda ungefär under samma tidsperiod','En grupp människor som bor på samma ort vid en viss tidpunkt.','En grupp människor som har samma yrke men kan vara olika gamla.','En grupp människor som går i samma förening oberoende av ålder.']),
('historia',3,'historia-22-p4','historia-22-p4-r259','vilka förändringar kan uppstå när ett samhälle producerar mer mat än det behöver direkt','Vissa människor kan arbeta med andra uppgifter och utbyte kan öka',array['Vissa människor kan arbeta med andra uppgifter och utbyte kan öka','Alla måste sluta samarbeta','Ingen behöver längre planera','Samhället försvinner'],'vilka förändringar kan uppstå när ett samhälle producerar mer mat än det behöver direkt','Vissa människor kan arbeta med andra uppgifter och utbyte kan öka',array['Vissa människor kan arbeta med andra uppgifter och utbyte kan öka','Fler människor måste sluta med hantverk eftersom all mat genast måste ätas upp.','Samhället måste alltid använda hela skörden till utsäde i stället för att byta varor.','Alla kan bara fortsätta med exakt samma arbetsuppgifter som tidigare.']),
('historia',6,'historia-16-p1','historia-16-p1-r259','vad var reformationen i europa på 1500 talet','En religiös rörelse som ledde till stora förändringar inom kristendomen',array['En religiös rörelse som ledde till stora förändringar inom kristendomen','En uppfinning av ångmaskinen','En period utan några kyrkor','En ny typ av jordbruk'],'vad var reformationen i europa på 1500 talet','En religiös rörelse som ledde till stora förändringar inom kristendomen',array['En religiös rörelse som ledde till stora förändringar inom kristendomen','En politisk rörelse som införde allmän rösträtt i Europas stater.','En vetenskaplig rörelse som organiserade universitetens forskning i kemi.','En ekonomisk rörelse som industrialiserade Europas verkstäder på 1500-talet.']),
('historia',6,'historia-17-p3','historia-17-p3-r259','vad var en viktig skillnad mellan ståndssamhälle och demokratiskt medborgarskap','Ståndssamhället gav olika grupper olika rättigheter, medan demokrati bygger på politisk jämlikhet som ideal',array['Ståndssamhället gav olika grupper olika rättigheter, medan demokrati bygger på politisk jämlikhet som ideal','Ståndssamhället hade allmän rösträtt','Demokrati innebär att bara adeln röstar','Det fanns ingen skillnad'],'vad var en viktig skillnad mellan ståndssamhälle och demokratiskt medborgarskap','Ståndssamhället gav olika grupper olika rättigheter, medan demokrati bygger på politisk jämlikhet som ideal',array['Ståndssamhället gav olika grupper olika rättigheter, medan demokrati bygger på politisk jämlikhet som ideal','Ståndssamhället gav alla lika politiska rättigheter, medan demokrati ger rättigheter enbart efter yrke.','Ståndssamhället byggde på val av stånd varje år, medan demokrati bygger på ärvda stånd.','Ståndssamhället och demokrati innebar att politiska rättigheter alltid bestämdes av familjens ställning.']),
('historia',6,'historia-18-p7','historia-18-p7-r259','varför spelar tidssamband roll när man bedömer en källa','En källa nära händelsen kan ha direkt information, men kan ändå vara vinklad',array['En källa nära händelsen kan ha direkt information, men kan ändå vara vinklad','En ny källa är alltid sann','En gammal källa är alltid värdelös','Datum behöver aldrig kontrolleras'],'varför spelar tidssamband roll när man bedömer en källa','En källa nära händelsen kan ha direkt information, men kan ändå vara vinklad',array['En källa nära händelsen kan ha direkt information, men kan ändå vara vinklad','En källa som skrevs först är alltid neutral och behöver inte granskas.','En källa som skrevs långt senare måste alltid ha bättre tillgång till förstahandsuppgifter.','En källa som ligger nära händelsen i tid kan aldrig vara beroende av andra personer.']),
('historia',6,'historia-19-p6','historia-19-p6-r259','vad innebär att en källa är beroende av en annan källa','Den återger information från den andra i stället för att vara ett oberoende belägg',array['Den återger information från den andra i stället för att vara ett oberoende belägg','Den är alltid äldre','Den är automatiskt mer trovärdig','Den saknar alltid datum'],'vad innebär att en källa är beroende av en annan källa','Den återger information från den andra i stället för att vara ett oberoende belägg',array['Den återger information från den andra i stället för att vara ett oberoende belägg','Den handlar om samma händelse men bygger på en självständig observation.','Den är skriven under samma år men av en person som inte kände den andra källan.','Den beskriver samma plats men en helt annan händelse än den andra källan.']),
('religion',3,'religion-1-p3','religion-1-p3-r259','vad är en tradition','Något människor brukar göra och föra vidare',array['Enbart en lag','Något människor brukar göra och föra vidare','En sorts väderkarta','En matematisk regel'],'vad är en tradition','Något människor brukar göra och föra vidare',array['Något som en person gör en enda gång utan att föra det vidare.','Något människor brukar göra och föra vidare','Något som måste bestämmas i lag innan en familj får göra det.','Något som människor alltid gör på exakt samma sätt i alla länder.']),
('religion',3,'religion-2-p2-r32','religion-2-p2-r32-r259','vad är en gudstjänst','En religiös samling där människor exempelvis ber eller sjunger',array['En religiös samling där människor exempelvis ber eller sjunger','Enbart en fotbollstävling','Ett möte om väder','En skolrast'],'vad är en gudstjänst','En religiös samling där människor exempelvis ber eller sjunger',array['En religiös samling där människor exempelvis ber eller sjunger','En samling där elever redovisar en skoluppgift för sin klass.','En samling där en domare leder en match mellan två lag.','En samling där en förening röstar om vem som ska bli kassör.']),
('religion',3,'religion-14-p1-r32','religion-14-p1-r32-r259','vad betyder ordet samvete','Känslan eller tanken om vad som är rätt och fel',array['En typ av skolbänk','Känslan eller tanken om vad som är rätt och fel','Bara en reglerad rast','Namnet på en högtid'],'vad betyder ordet samvete','Känslan eller tanken om vad som är rätt och fel',array['Förmågan att komma ihåg viktiga datum från förr.','Känslan eller tanken om vad som är rätt och fel','Känslan av att vara trött efter att ha sprungit länge.','Förmågan att avgöra hur långt det är till en plats.']),
('religion',5,'religion-6-p2','religion-6-p2-r259','vad menas med en livsåskådning','Tankar om livet, människan och vad som är viktigt',array['En sorts karta','Ett väderstreck','En matematisk formel','Tankar om livet, människan och vad som är viktigt'],'vad menas med en livsåskådning','Tankar om livet, människan och vad som är viktigt',array['En lista över de regler som gäller på en viss skola.','En beskrivning av hur olika länder delar in sina årstider.','En samling fakta om hur kroppens olika organ fungerar.','Tankar om livet, människan och vad som är viktigt']),
('religion',5,'religion-13-p1','religion-13-p1-r259','vad är ett etiskt dilemma','Ett svårt val där viktiga värden står mot varandra',array['Att välja favoritfärg','Ett svårt val där viktiga värden står mot varandra','Att läsa en karta','Att lösa 2 + 2'],'vad är ett etiskt dilemma','Ett svårt val där viktiga värden står mot varandra',array['Ett val där båda alternativen har exakt samma konsekvenser för alla.','Ett svårt val där viktiga värden står mot varandra','Ett val där det bara gäller att räkna fram ett numeriskt svar.','Ett val där en regel redan avgör saken utan konflikt mellan värden.']),
('religion',6,'religion-10-p2','religion-10-p2-r259','en klasskamrat beskriver sin tro på ett sätt du inte känner igen vad är bäst','Lyssna respektfullt och komma ihåg att människor inom samma religion kan tänka olika',array['Lyssna respektfullt och komma ihåg att människor inom samma religion kan tänka olika','Säga att personen har fel direkt','Anta att alla andra tror likadant','Göra narr av personen'],'en klasskamrat beskriver sin tro på ett sätt du inte känner igen vad är bäst','Lyssna respektfullt och komma ihåg att människor inom samma religion kan tänka olika',array['Lyssna respektfullt och komma ihåg att människor inom samma religion kan tänka olika','Utgå från att klasskamraten måste ha missförstått sin egen tro.','Avbryt och förklara att alla som tillhör religionen måste tycka likadant.','Undvik att lyssna eftersom bara det du tidigare lärt dig kan vara korrekt.']),
('biologi',3,'biology-repeatfix-g3-1','biology-repeatfix-g3-1-r259','vad visar en enkel näringskedja','Hur energi förs vidare när organismer äter varandra',array['Hur berg bildas','Hur vatten kokar','Hur månen rör sig','Hur energi förs vidare när organismer äter varandra'],'vad visar en enkel näringskedja','Hur energi förs vidare när organismer äter varandra',array['Hur olika djur är ordnade efter hur stora de är.','Hur vatten rör sig mellan hav, moln och land.','Hur olika växter är ordnade efter när de blommar.','Hur energi förs vidare när organismer äter varandra']),
('biologi',6,'bio6-v23-b6-q6','bio6-v23-b6-q6-r259','vad är antibiotikaresistens','När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade',array['När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade','När virus blir till svampar','När alla bakterier slutar dela sig','När kroppen blir resistent mot vatten'],'vad är antibiotikaresistens','När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade',array['När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade','När en människas kropp vänjer sig vid antibiotika så att alla bakterier blir okänsliga.','När en bakterie förökar sig snabbt utan att dess känslighet för antibiotika ändras.','När ett antibiotikum förstörs i en förpackning innan det används.']),
('biologi',5,'biologi-15-p10-r34','biologi-15-p10-r34-r259','vad betyder det att mat innehåller kostfiber','Den innehåller ämnen som inte bryts ner helt av våra egna matsmältningsenzymer',array['Den innehåller ämnen som inte bryts ner helt av våra egna matsmältningsenzymer','Den innehåller benvävnad','Den ger automatiskt alla vitaminer','Den består endast av vatten'],'vad betyder det att mat innehåller kostfiber','Den innehåller ämnen som inte bryts ner helt av våra egna matsmältningsenzymer',array['Den innehåller ämnen som inte bryts ner helt av våra egna matsmältningsenzymer','Den innehåller ämnen som alltid bryts ned fullständigt till aminosyror i magsäcken.','Den innehåller endast fetter som snabbt tas upp från tunntarmen.','Den innehåller kolhydrater som alltid omvandlas helt till glukos av våra enzymer.']),
('fysik',6,'fysik-20-p3-r35','fysik-20-p3-r35-r259','vad anger strömstyrkan i en krets','Hur mycket elektrisk laddning som passerar per sekund',array['Hur fort ljus färdas','Hur mycket elektrisk laddning som passerar per sekund','Hur stor lampan är','Hur varmt batteriet är'],'vad anger strömstyrkan i en krets','Hur mycket elektrisk laddning som passerar per sekund',array['Hur mycket energi som överförs per elektrisk laddning i kretsen.','Hur mycket elektrisk laddning som passerar per sekund','Hur mycket elektrisk energi som omvandlas per sekund i kretsen.','Hur stort motstånd kretsen har mot en elektrisk ström.']),
('kemi',5,'kemi-8-p1-r36','kemi-8-p1-r36-r259','vad är en legering till exempel brons','Ett metalliskt material av minst två grundämnen',array['Ett lager av papper','En typ av rent vatten','En ren gas','Ett metalliskt material av minst två grundämnen'],'vad är en legering till exempel brons','Ett metalliskt material av minst två grundämnen',array['Ett rent grundämne som alltid består av bara en sorts atomer.','Ett material där metallbitar ligger bredvid varandra utan att bilda ett gemensamt material.','Ett ämne som måste bestå av exakt två ickemetaller.','Ett metalliskt material av minst två grundämnen']),
('kemi',6,'kemi-19-p5-r36','kemi-19-p5-r36-r259','varför är växande träd en del av kolets kretslopp','De kan ta upp koldioxid genom fotosyntesen och lagra kol i biomassa',array['De tar bort jordens alla gaser','De kan ta upp koldioxid genom fotosyntesen och lagra kol i biomassa','De kan inte innehålla kol','De består enbart av vattenånga'],'varför är växande träd en del av kolets kretslopp','De kan ta upp koldioxid genom fotosyntesen och lagra kol i biomassa',array['De kan ta upp kvävgas genom fotosyntesen och omvandla den till kol.','De kan ta upp koldioxid genom fotosyntesen och lagra kol i biomassa','De kan omvandla syre från luften direkt till nya kolatomer i veden.','De kan ta upp vatten ur jorden och låta allt kol försvinna ur kretsloppet.']),
('samhallskunskap',6,'samhallskunskap-21-p4-r33','samhallskunskap-21-p4-r33-r259','hur skiljer sig ett politiskt vallöfte från ett fattat beslut','Ett löfte beskriver föreslagen politik, ett beslut har antagits enligt beslutsgången',array['Ett beslut saknar alltid konsekvenser','Ett vallöfte är alltid en ny lag','Ett löfte beskriver föreslagen politik, ett beslut har antagits enligt beslutsgången','Ett löfte kan aldrig ändras'],'hur skiljer sig ett politiskt vallöfte från ett fattat beslut','Ett löfte beskriver föreslagen politik, ett beslut har antagits enligt beslutsgången',array['Ett löfte har redan blivit en bindande lag, medan ett beslut fortfarande bara är ett förslag.','Ett löfte antas alltid i riksdagen, medan ett beslut bara får fattas under en valkampanj.','Ett löfte beskriver föreslagen politik, ett beslut har antagits enligt beslutsgången','Ett löfte och ett beslut innebär båda att förslaget genast är genomfört i praktiken.']),
('svenska',3,'svenska-22-p3-r28','svenska-22-p3-r28-r259','vilken mening kan delas i två hela meningar utan att ändra innehållet','Det snöar och vi tar på oss vinterkläder.',array['Det snöar och vi tar på oss vinterkläder.','När det snöar','De varma kläderna','I den vita snön'],'vilken mening kan delas i två hela meningar utan att ändra innehållet','Det snöar och vi tar på oss vinterkläder.',array['Det snöar och vi tar på oss vinterkläder.','När snön börjar falla över den lilla byn.','Med varma kläder på väg till skolan.','De stora snöflingorna på den vita marken.']),
('svenska',6,'svenska-15-p4-r28','svenska-15-p4-r28-r259','du vill övertyga skolan om att införa en läshörna vilket argument ger bäst stöd åt förslaget','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.',array['Hörnan kan ligga var som helst.','Många stolar är blå.','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.','Vissa böcker har långa titlar.'],'du vill övertyga skolan om att införa en läshörna vilket argument ger bäst stöd åt förslaget','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.',array['En läshörna kan få samma färg som skolans andra möbler.','En läshörna kan ha ett namn som liknar skolans andra rum.','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.','En läshörna kan ligga där en tidigare hylla har stått.']),
('svenska',6,'svenska-15-p7-r28','svenska-15-p7-r28-r259','vilken mening skiljer tydligast ett argument från själva förslaget','Skolan bör ha fler vattenstationer eftersom elever behöver kunna dricka under dagen.',array['Det finns vatten och skola.','Skolan bör ha fler vattenstationer eftersom elever behöver kunna dricka under dagen.','Vatten är vatten.','En vattenstation står i en korridor.'],'vilken mening skiljer tydligast ett argument från själva förslaget','Skolan bör ha fler vattenstationer eftersom elever behöver kunna dricka under dagen.',array['Skolan bör ha fler vattenstationer och även måla om korridorerna.','Skolan bör ha fler vattenstationer eftersom elever behöver kunna dricka under dagen.','Skolan bör ha fler vattenstationer på två av skolans våningar.','Skolan bör ha fler vattenstationer, helst med blå och gröna detaljer.']),
('svenska',6,'svenska-30-p5','svenska-30-p5-r259','vilken formulering passar bäst i ett mejl till rektorn om ett önskat klassbesök','Hej! Skulle vi kunna boka ett besök på museet som en del av undervisningen?',array['Hej! Skulle vi kunna boka ett besök på museet som en del av undervisningen?','Tja! Fixa museum åt oss nu!','Museum!!! NU!!!','Asså, typ dra dit va?'],'vilken formulering passar bäst i ett mejl till rektorn om ett önskat klassbesök','Hej! Skulle vi kunna boka ett besök på museet som en del av undervisningen?',array['Hej! Skulle vi kunna boka ett besök på museet som en del av undervisningen?','Hej! Jag skriver för att meddela att vi redan har bestämt datum för museibesöket.','Hej! Du får ordna besöket på museet direkt utan att fråga oss om datum.','Hej! Jag undrar om du kan boka någon aktivitet, men jag tänker inte berätta vilken.']),
('geografi',3,'geografi-block-2-d2-r30','geografi-block-2-d2-r30-r259','en kartpil pekar åt norr men kartan hålls upp och ned vad måste du göra','Vända kartan så pilen stämmer med riktningen',array['Rita om alla hus','Byta namn på norr','Ignorera pilen','Vända kartan så pilen stämmer med riktningen'],'en kartpil pekar åt norr men kartan hålls upp och ned vad måste du göra','Vända kartan så pilen stämmer med riktningen',array['Vända kartan så att pilen pekar mot söder','Hålla kartan så att närmaste väg alltid pekar uppåt','Vända kartan så att pilen pekar åt det håll du går','Vända kartan så pilen stämmer med riktningen']),
('geografi',6,'geografi-6-p2','geografi-6-p2-r259','varför kan översvämningar få större följder i vissa områden','Bebyggelse och bristande skydd kan göra fler människor och byggnader utsatta',array['Bebyggelse och bristande skydd kan göra fler människor och byggnader utsatta','Alla områden har samma risk','Vatten påverkar aldrig vägar','Översvämningar sker bara i öknar'],'varför kan översvämningar få större följder i vissa områden','Bebyggelse och bristande skydd kan göra fler människor och byggnader utsatta',array['Bebyggelse och bristande skydd kan göra fler människor och byggnader utsatta','Lika högt vatten ger alltid lika stora skador oavsett hur området används','Områden med färre invånare får alltid störst skador oavsett skydd','Endast mängden regn avgör följderna, inte var hus och vägar ligger']),
('geografi',6,'geografi-6-p6','geografi-6-p6-r259','hur kan klimatförändringar påverka människors sårbarhet','Värme, torka eller översvämningar kan bli svårare att hantera i vissa områden',array['Värme, torka eller översvämningar kan bli svårare att hantera i vissa områden','De påverkar aldrig samhällen','De gör alla platser lika torra','De stoppar all migration'],'hur kan klimatförändringar påverka människors sårbarhet','Värme, torka eller översvämningar kan bli svårare att hantera i vissa områden',array['Värme, torka eller översvämningar kan bli svårare att hantera i vissa områden','Varmare klimat innebär att risken blir densamma i alla delar av världen','Samhällets sårbarhet minskar automatiskt när årsmedeltemperaturen stiger','Väderrelaterad sårbarhet påverkas endast av hur många som bor i landet']),
('geografi',5,'geografi-17-p4','geografi-17-p4-r259','varför behöver städer planera grönområden','De kan ge rekreation, skugga och hjälpa till att ta hand om regnvatten',array['De kan ge rekreation, skugga och hjälpa till att ta hand om regnvatten','De gör kollektivtrafik omöjlig','De stoppar all växtlighet','De behövs bara på kartor'],'varför behöver städer planera grönområden','De kan ge rekreation, skugga och hjälpa till att ta hand om regnvatten',array['De kan ge rekreation, skugga och hjälpa till att ta hand om regnvatten','De kan ersätta all annan dagvattenhantering oavsett mark och nederbörd','De gör att staden inte längre behöver planera gångvägar och mötesplatser','De kan användas för att leda allt regnvatten direkt till gator och torg']),
('historia',3,'historia-22-p2-r31','historia-22-p2-r31-r259','vilken uppgift kunde en bonde utföra på våren före moderna traktorer','Så frön och plöja med hjälp av djur eller handredskap',array['Programmera en robot','Sälja tågbiljetter','Tillverka mobiltelefoner','Så frön och plöja med hjälp av djur eller handredskap'],'vilken uppgift kunde en bonde utföra på våren före moderna traktorer','Så frön och plöja med hjälp av djur eller handredskap',array['Skörda trädens mogna äpplen och lägga dem i vinterförråd','Tröska hela årets mogna säd och packa den i säckar','Bärga årets mogna råg från åkern inför vinterförvaringen','Så frön och plöja med hjälp av djur eller handredskap']),
('historia',3,'historia-24-p2-r31','historia-24-p2-r31-r259','varför kunde vikingatidens båtar användas både på hav och i vissa floder','Många var byggda för att kunna färdas även på grunt vatten',array['De hade moderna motorer','De flög över vattnet','De behövde järnvägsspår','Många var byggda för att kunna färdas även på grunt vatten'],'varför kunde vikingatidens båtar användas både på hav och i vissa floder','Många var byggda för att kunna färdas även på grunt vatten',array['Många hade djup köl som krävde djupa vatten hela vägen','Många behövde hamnar längs varje flod för att kunna flyta','Många var byggda för att enbart kunna segla på öppet hav','Många var byggda för att kunna färdas även på grunt vatten']),
('historia',6,'historia-11-p2','historia-11-p2-r259','vilket exempel visar förändrade levnadsvillkor','En familj får rinnande vatten där de tidigare hämtade vatten i en brunn',array['En familj får rinnande vatten där de tidigare hämtade vatten i en brunn','En gammal sten ligger kvar','En flod har samma namn','Ett årtal skrivs på en tidslinje'],'vilket exempel visar förändrade levnadsvillkor','En familj får rinnande vatten där de tidigare hämtade vatten i en brunn',array['En familj får rinnande vatten där de tidigare hämtade vatten i en brunn','En familj har fortsatt att hämta vatten i samma brunn på samma sätt','En familj använder fortfarande samma arbetstider och redskap som förr','En familj bor kvar med samma vattenförsörjning och samma uppvärmning']),
('historia',6,'historia-block-16-d3-r31','historia-block-16-d3-r31-r259','vad innebar indelningsverket i det äldre sverige','En organisation för att ordna bland annat soldaters försörjning genom gårdar och torp',array['Ett system för att mäta stjärnor','Ett sätt att välja allmän riksdag','En järnvägsreform','En organisation för att ordna bland annat soldaters försörjning genom gårdar och torp'],'vad innebar indelningsverket i det äldre sverige','En organisation för att ordna bland annat soldaters försörjning genom gårdar och torp',array['En organisation där städer valde kungens efterträdare genom allmänna val','En organisation för att bygga järnvägar med arbetskraft från gårdar och torp','En organisation där socknar tog ut avgifter för att driva handelshamnar','En organisation för att ordna bland annat soldaters försörjning genom gårdar och torp']),
('historia',6,'historia-17-p4','historia-17-p4-r259','hur kan ett arkeologiskt fynd dateras','Genom metoder som jämför material, lager eller radioaktiva ämnens sönderfall',array['Genom metoder som jämför material, lager eller radioaktiva ämnens sönderfall','Genom att fråga föremålet','Enbart genom att gissa dess färg','Alla fynd dateras till samma år'],'hur kan ett arkeologiskt fynd dateras','Genom metoder som jämför material, lager eller radioaktiva ämnens sönderfall',array['Genom metoder som jämför material, lager eller radioaktiva ämnens sönderfall','Genom att bedöma föremålets skönhet och anta att dekorerade fynd alltid är äldre','Genom att mäta fyndets vikt och anta att alla tunga föremål hör till samma tid','Genom att utgå från dagens marknivå utan att jämföra fyndets sammanhang']),
('historia',6,'historia-27-p7-v31','historia-27-p7-v31-r259','hur kunde 1800 talets industrialisering påverka kvinnors arbete','Vissa fick nya lönearbeten samtidigt som många fortsatte med obetalt arbete i hemmet',array['Vissa fick nya lönearbeten samtidigt som många fortsatte med obetalt arbete i hemmet','Alla kvinnor gjorde exakt samma arbete','Hemarbete upphörde genast','Löneskillnader försvann automatiskt'],'hur kunde 1800 talets industrialisering påverka kvinnors arbete','Vissa fick nya lönearbeten samtidigt som många fortsatte med obetalt arbete i hemmet',array['Vissa fick nya lönearbeten samtidigt som många fortsatte med obetalt arbete i hemmet','Fabriksarbete ersatte omedelbart alla kvinnors omsorgsarbete och hushållssysslor','Alla kvinnor utestängdes från lönearbete när de nya fabrikerna började byggas','Kvinnors och mäns löner blev omedelbart lika inom alla industrins yrken']),
('religion',3,'religion-1-p1','religion-1-p1-r259','vad kan en religiös högtid vara','En särskild dag som firas inom en religion',array['En karta över vägar','En sorts väder','En matematisk regel','En särskild dag som firas inom en religion'],'vad kan en religiös högtid vara','En särskild dag som firas inom en religion',array['En vanlig skoldag med den vanliga undervisningen','En regel om hur man räknar tiden i en kalender','En dag som bara betecknar början på en ny månad','En särskild dag som firas inom en religion']),
('religion',3,'religion-4-p6-r32','religion-4-p6-r32-r259','vad är en myt i religionskunskap','En traditionell berättelse om exempelvis gudar eller världens ursprung',array['En traditionell berättelse om exempelvis gudar eller världens ursprung','En vanlig inköpslista','Enbart en tidningsannons','Ett räknesätt'],'vad är en myt i religionskunskap','En traditionell berättelse om exempelvis gudar eller världens ursprung',array['En traditionell berättelse om exempelvis gudar eller världens ursprung','En lista över historiska datum som inte berättar något om deras innebörd','En instruktion som enbart visar hur en viss byggnad ska konstrueras','En tabell över vilka dagar som har flest timmar med solljus']),
('religion',3,'religion-5-p5-r32','religion-5-p5-r32-r259','vad är en noaidi eller nåjd i äldre samiska traditioner','En person med en särskild religiös roll',array['En sorts byggnad','En person med en särskild religiös roll','En högtidsmåltid','Ett årstidstecken'],'vad är en noaidi eller nåjd i äldre samiska traditioner','En person med en särskild religiös roll',array['En grupp släktingar som samlas vid ett gemensamt fiske','En person med en särskild religiös roll','En särskild sorts redskap som används för att sy kläder','En benämning på ett område där en familj bor']),
('religion',3,'religion-15-p4-r32','religion-15-p4-r32-r259','vad symboliserar vattnet ofta vid ett kristet dop','En början och tillhörighet till den kristna gemenskapen',array['Att vinna ett lopp','Att mäta havets djup','En början och tillhörighet till den kristna gemenskapen','Att skörda spannmål'],'vad symboliserar vattnet ofta vid ett kristet dop','En början och tillhörighet till den kristna gemenskapen',array['Att personen har blivit utsedd att leda alla gudstjänster','Att personen automatiskt har fått en ny namnteckning','En början och tillhörighet till den kristna gemenskapen','Att personen lovar att aldrig mer besöka en annan kyrkobyggnad']),
('religion',3,'religion-15-p6-r32','religion-15-p6-r32-r259','vad är en liknelse när jesus berättar en sådan','En kort berättelse som hjälper lyssnaren förstå ett budskap',array['En exakt karta','En kort berättelse som hjälper lyssnaren förstå ett budskap','En lista över kungar','En sång utan ord'],'vad är en liknelse när jesus berättar en sådan','En kort berättelse som hjälper lyssnaren förstå ett budskap',array['En uppräkning av alla orter Jesus besökte under sina resor','En kort berättelse som hjälper lyssnaren förstå ett budskap','En instruktion för att mäta längden på en väg mellan två städer','En lista över namn utan någon berättelse eller lärdom']),
('religion',3,'religion-25-p7','religion-25-p7-r259','vilket påstående om muslimer är mest korrekt','Muslimer har olika traditioner och sätt att praktisera sin tro',array['Alla lever exakt likadant','Ingen muslim ber','Alla bor i samma land','Muslimer har olika traditioner och sätt att praktisera sin tro'],'vilket påstående om muslimer är mest korrekt','Muslimer har olika traditioner och sätt att praktisera sin tro',array['Muslimer över hela världen firar alla högtider på exakt samma sätt','Muslimer i alla länder använder samma språk i alla vardagssamtal','Muslimer måste tillhöra samma religiösa inriktning över hela världen','Muslimer har olika traditioner och sätt att praktisera sin tro']),
('religion',5,'religion-6-p6','religion-6-p6-r259','vad är en tradition','Något människor brukar göra och föra vidare',array['En väderkarta','En matematisk regel','Något människor brukar göra och föra vidare','Enbart en lag'],'vad är en tradition','Något människor brukar göra och föra vidare',array['Något som händer en enda gång utan att någon vill upprepa det','Något som betyder att alla människor måste ha samma åsikt','Något människor brukar göra och föra vidare','Något som aldrig får förändras när en ny generation tar över']),
('religion',5,'religion-6-p8','religion-6-p8-r259','vad är en helig byggnad','En plats med särskild religiös betydelse',array['En räkneoperation','En vanlig vägskylt','En plats med särskild religiös betydelse','Ett väderfenomen'],'vad är en helig byggnad','En plats med särskild religiös betydelse',array['En plats som automatiskt blir helig för att huset är mycket gammalt','En plats där varje besökare måste tycka precis samma sak','En plats med särskild religiös betydelse','En plats som alltid är helig för att många människor bor där']),
('religion',5,'religion-6-p11-v32','religion-6-p11-v32-r259','vilket exempel visar en icke religiös tradition','En familj träffas varje år på en födelsedag utan religiösa inslag',array['En muslim ber salat','En familj träffas varje år på en födelsedag utan religiösa inslag','En kristen tar nattvard','En hindu gör puja'],'vilket exempel visar en icke religiös tradition','En familj träffas varje år på en födelsedag utan religiösa inslag',array['En muslim ber salat varje dag som en del av sin religiösa praktik','En familj träffas varje år på en födelsedag utan religiösa inslag','En kristen deltar i nattvarden varje år som en del av sin tro','En hindu utför puja vid ett altare som en del av sin tro']),
('religion',6,'religion-9-p1','religion-9-p1-r259','vad är ett etiskt dilemma','Två viktiga värden står mot varandra i ett svårt val',array['Att välja favoritfärg','Att läsa en väderkarta','Att lösa 2 + 2','Två viktiga värden står mot varandra i ett svårt val'],'vad är ett etiskt dilemma','Två viktiga värden står mot varandra i ett svårt val',array['Två enkla sätt att välja samma rättvisa lösning utan konflikt','Två påståenden där det ena kan motbevisas med en enkel mätning','Två likvärdiga färger där inget val påverkar något viktigt värde','Två viktiga värden står mot varandra i ett svårt val']),
('religion',6,'religion-11-p1','religion-11-p1-r259','vad menas med en livsåskådning','Tankar om livet, människan och vad som är viktigt',array['Tankar om livet, människan och vad som är viktigt','En matematisk formel','Ett väderstreck','En sorts karta'],'vad menas med en livsåskådning','Tankar om livet, människan och vad som är viktigt',array['Tankar om livet, människan och vad som är viktigt','Tankar om hur ett lands vägnät kan planeras för att minska trängsel','Regler för hur datum ska skrivas likadant i alla officiella dokument','Uppgifter om en persons födelseort utan tankar om livet eller värden']),
('religion',6,'religion-21-p10-r32','religion-21-p10-r32-r259','vad visar att hinduism och buddhism har både gemensamma och olika tankar','Båda har kretsloppsföreställningar men olika syn på exempelvis jaget och befrielse',array['Båda har kretsloppsföreställningar men olika syn på exempelvis jaget och befrielse','De har helt samma lära','De saknar alla historiska samband','De delar exakt samma heliga skrifter'],'vad visar att hinduism och buddhism har både gemensamma och olika tankar','Båda har kretsloppsföreställningar men olika syn på exempelvis jaget och befrielse',array['Båda har kretsloppsföreställningar men olika syn på exempelvis jaget och befrielse','Båda lär att en oföränderlig själ har exakt samma roll i varje religiös riktning','Båda har samma syn på befrielse och föreskriver alltid identiska religiösa handlingar','Båda saknar föreställningar om återfödelse och betonar endast ett enda jordeliv']),
('biologi',5,'biologi-14-r34-extra-11','biologi-14-r34-extra-11-r259','var sitter människans hjärta i förhållande till lungorna','I bröstkorgen mellan lungorna, något åt vänster',array['I bröstkorgen mellan lungorna, något åt vänster','Längst upp i huvudet','Under urinblåsan','Bakom knäna'],'var sitter människans hjärta i förhållande till lungorna','I bröstkorgen mellan lungorna, något åt vänster',array['I bröstkorgen mellan lungorna, något åt vänster','I bröstkorgen utanför höger lunga nära kroppens högra sida','I bukhålan under diafragman mellan magsäcken och levern','I bröstkorgen inne i den vänstra lungan bakom dess vävnad']),
('biologi',5,'biologi-16-r34-extra-11','biologi-16-r34-extra-11-r259','vad skiljer frivilliga rörelser från många inre organfunktioner','Vi kan medvetet bestämma många skelettmuskelrörelser, medan flera organfunktioner sköts automatiskt',array['Vi måste medvetet styra varje hjärtslag','Skelettmuskler har aldrig kontakt med nerver','Vi kan medvetet bestämma många skelettmuskelrörelser, medan flera organfunktioner sköts automatiskt','Alla organ styrs alltid med viljan'],'vad skiljer frivilliga rörelser från många inre organfunktioner','Vi kan medvetet bestämma många skelettmuskelrörelser, medan flera organfunktioner sköts automatiskt',array['Vi bestämmer medvetet varje hjärtslag, medan skelettmusklerna aldrig påverkas av viljan','Vi styr alla rörelser och organfunktioner med viljan även när vi sover djupt','Vi kan medvetet bestämma många skelettmuskelrörelser, medan flera organfunktioner sköts automatiskt','Vi har ingen medveten kontroll över skelettmusklerna, men styr varje matsmältningsrörelse själva']),
('fysik',3,'fysik-21-r35-extra-9','fysik-21-r35-extra-9-r259','hur tar du reda på om en metallbricka är magnetisk','Håll en magnet nära och observera om den dras dit',array['Se om den är blank','Håll en magnet nära och observera om den dras dit','Mät brickans bredd','Känn om den är kall'],'hur tar du reda på om en metallbricka är magnetisk','Håll en magnet nära och observera om den dras dit',array['Håll en linjal nära och se om brickans längd förändras','Håll en magnet nära och observera om den dras dit','Håll en lampa nära och se om brickan reflekterar ljuset','Håll brickan bredvid en träbit och jämför deras färger']),
('fysik',3,'fysik-21-r35-extra-11','fysik-21-r35-extra-11-r259','vilken slutsats passar när ett träblock flyter men en lika stor järnbit sjunker','Materialets egenskaper spelar roll för om föremålet flyter',array['Storlek ensam avgör alltid','Materialets egenskaper spelar roll för om föremålet flyter','Trä har ingen vikt','Vattnet drar bara i järn'],'vilken slutsats passar när ett träblock flyter men en lika stor järnbit sjunker','Materialets egenskaper spelar roll för om föremålet flyter',array['Materialets färg bestämmer alltid om föremålet sjunker eller flyter','Materialets egenskaper spelar roll för om föremålet flyter','Föremålets volym ensam avgör om föremålet sjunker eller flyter','Vattnet påverkar bara metaller och ger ingen lyftkraft åt trä']),
('fysik',3,'fysik-22-r35-extra-10','fysik-22-r35-extra-10-r259','vilket slags el är lämpligt när barn provar en enkel lampkrets med en vuxen','En lågspänningskrets med batteri avsedd för försök',array['En lågspänningskrets med batteri avsedd för försök','Ett vägguttag','En skadad elkabel','En öppnad nätadapter'],'vilket slags el är lämpligt när barn provar en enkel lampkrets med en vuxen','En lågspänningskrets med batteri avsedd för försök',array['En lågspänningskrets med batteri avsedd för försök','En strömlös modellkrets för att enbart visa symbolerna','En bild av en lampkrets som inte innehåller någon strömkälla','En leksakslampa utan tillgång till någon strömkälla']),
('fysik',5,'fysik-10-p8-r35','fysik-10-p8-r35-r259','vad visar en ljusfläck som flyttas när en spegel vrids','Reflekterat ljus byter riktning när spegelns vinkel ändras',array['Reflekterat ljus byter riktning när spegelns vinkel ändras','Ljushastigheten fördubblas','Rummet ändrar form','Spegeln blir ett batteri'],'vad visar en ljusfläck som flyttas när en spegel vrids','Reflekterat ljus byter riktning när spegelns vinkel ändras',array['Reflekterat ljus byter riktning när spegelns vinkel ändras','Ljusets fart i luften ökar enbart när spegelns vinkel ändras','Ljusets färg ändras alltid till blått när spegelns vinkel ändras','Ljuskällans läge ändras fysiskt när spegelns vinkel ändras']),
('fysik',5,'fysik-13-p6-r35','fysik-13-p6-r35-r259','varför inträffar solförmörkelse bara ibland vid nymåne','Månens bana lutar så den oftast passerar över eller under solen sett från jorden',array['Månen blir genomskinlig varje månad','Solen slocknar slumpmässigt','Jorden upphör att rotera','Månens bana lutar så den oftast passerar över eller under solen sett från jorden'],'varför inträffar solförmörkelse bara ibland vid nymåne','Månens bana lutar så den oftast passerar över eller under solen sett från jorden',array['Månens bana ligger exakt i samma plan men månen är osynlig när den passerar solen','Månens bana lutar så att jorden alltid hamnar mellan månen och solen vid nymåne','Månens bana är exakt cirkulär och varje nymåne inträffar därför bakom jorden','Månens bana lutar så den oftast passerar över eller under solen sett från jorden']),
('fysik',5,'fysik-25-r35-extra-11','fysik-25-r35-extra-11-r259','två väderprognoser för samma dag skiljer sig hur bör du bedöma dem','Jämför tidpunkt, osäkerhet och vilka modeller eller observationer de bygger på',array['Jämför tidpunkt, osäkerhet och vilka modeller eller observationer de bygger på','Radera alla mätdata','Anta att båda är exakta','Välj alltid den som visar mest sol'],'två väderprognoser för samma dag skiljer sig hur bör du bedöma dem','Jämför tidpunkt, osäkerhet och vilka modeller eller observationer de bygger på',array['Jämför tidpunkt, osäkerhet och vilka modeller eller observationer de bygger på','Välj den som har flest decimaler och anta att den därför alltid har minst osäkerhet','Jämför endast prognosernas färger och utgå från att den ljusaste alltid stämmer','Gör ett medelvärde av prognoserna och anta att det måste bli exakt rätt värde']),
('kemi',5,'kemi-8-p5-r36','kemi-8-p5-r36-r259','vad tillverkas många vanliga plaster huvudsakligen av','Råvaror baserade på olja eller naturgas, ibland biomassa',array['Råvaror baserade på olja eller naturgas, ibland biomassa','Enbart järnmalm','Enbart vanligt vatten','Enbart bordssalt'],'vad tillverkas många vanliga plaster huvudsakligen av','Råvaror baserade på olja eller naturgas, ibland biomassa',array['Råvaror baserade på olja eller naturgas, ibland biomassa','Råvaror baserade på malm som enbart innehåller metallen järn','Råvaror bestående av rent bordssalt utan andra ingredienser','Råvaror bestående av rent vatten utan kolhaltiga ämnen']),
('kemi',5,'kemi-26-r36-extra-11','kemi-26-r36-extra-11-r259','hur kan en elev på ett säkert sätt jämföra två okända etiketter i kemin','Läsa och jämföra de tryckta säkerhetsuppgifterna utan att öppna produkterna',array['Smaka en droppe från varje','Läsa och jämföra de tryckta säkerhetsuppgifterna utan att öppna produkterna','Öppna båda och lukta','Blanda deras innehåll'],'hur kan en elev på ett säkert sätt jämföra två okända etiketter i kemin','Läsa och jämföra de tryckta säkerhetsuppgifterna utan att öppna produkterna',array['Läsa förpackningarnas färgnamn och jämföra dem utan att kontrollera säkerhetsuppgifterna','Läsa och jämföra de tryckta säkerhetsuppgifterna utan att öppna produkterna','Läsa produktnamnen och anta att två liknande namn alltid har samma säkerhetsrisker','Räkna antalet ord på förpackningarna utan att läsa vad varningstexterna betyder']),
('kemi',3,'kemi-4-p2-r36','kemi-4-p2-r36-r259','vad gör du först om du vill veta om ett material flyter','Formulera vad du vill undersöka och observera materialet i vatten med en vuxen',array['Skriv ett resultat utan att testa','Formulera vad du vill undersöka och observera materialet i vatten med en vuxen','Bestäm att alla saker flyter','Mät materialets färg med en linjal'],'vad gör du först om du vill veta om ett material flyter','Formulera vad du vill undersöka och observera materialet i vatten med en vuxen',array['Bestämma i förväg att alla material flyter och sedan skriva det som resultat','Formulera vad du vill undersöka och observera materialet i vatten med en vuxen','Jämföra materialens färg och anta att föremål med lika färg flyter på samma sätt','Mäta materialets längd och bestämma att längre föremål alltid flyter på vatten']),
('kemi',3,'kemi-13-p2-r36','kemi-13-p2-r36-r259','vilket material behöver man bearbeta för att framställa en järnprodukt','Järnhaltig malm eller återvunnet järn',array['Järnhaltig malm eller återvunnet järn','Vattenånga','Rent sandpapper','Torrt bröd'],'vilket material behöver man bearbeta för att framställa en järnprodukt','Järnhaltig malm eller återvunnet järn',array['Järnhaltig malm eller återvunnet järn','Kopparhaltig malm eller återvunnen ren koppar','Aluminiumhaltig malm eller återvunnet rent aluminium','Zinkhaltig malm eller återvunnen ren zink']),
('kemi',3,'kemi-14-p8-r36','kemi-14-p8-r36-r259','vilket material passar ofta som botten på en lätt engångspapperspåse','Stadigt papper anpassat för belastningen',array['Lös jord','Stadigt papper anpassat för belastningen','Torrt salt','Vattenånga'],'vilket material passar ofta som botten på en lätt engångspapperspåse','Stadigt papper anpassat för belastningen',array['Tunt silkespapper som lätt går sönder vid belastning','Stadigt papper anpassat för belastningen','Löst pappersdamm som inte håller ihop vid belastning','Mjukt papper som redan har rivits i små lösa bitar']),
('kemi',6,'kemi-16-p3-r36','kemi-16-p3-r36-r259','vilken är reaktionsprodukten när järn reagerar med syre och vatten vid rostning','Rost, en blandning av järnets oxider och närstående föreningar',array['Rent vatten enbart','Rost, en blandning av järnets oxider och närstående föreningar','Bordssalt','Rent aluminium'],'vilken är reaktionsprodukten när järn reagerar med syre och vatten vid rostning','Rost, en blandning av järnets oxider och närstående föreningar',array['En blandning av kopparoxider och deras närstående föreningar','Rost, en blandning av järnets oxider och närstående föreningar','Rent metalliskt järn utan några syre- eller vattenhaltiga föreningar','En blandning av aluminiumoxider och deras närstående föreningar']),
('kemi',6,'kemi-16-p6-r36','kemi-16-p6-r36-r259','hur kan massans bevarande undersökas i en säker lärarledd jämförelse','Jämför den sammanlagda massan före och efter och räkna med alla ämnen som lämnar eller tillförs',array['Väg bara den synliga resten','Väg enbart den ena reaktanten','Jämför den sammanlagda massan före och efter och räkna med alla ämnen som lämnar eller tillförs','Jämför färgen i stället för massan'],'hur kan massans bevarande undersökas i en säker lärarledd jämförelse','Jämför den sammanlagda massan före och efter och räkna med alla ämnen som lämnar eller tillförs',array['Jämför massan före och efter men bortse från alla ämnen som lämnar försöksbehållaren','Jämför endast den största fasta bitens massa och utelämna andra ämnen i jämförelsen','Jämför den sammanlagda massan före och efter och räkna med alla ämnen som lämnar eller tillförs','Jämför endast volymen före och efter och anta att lika volym alltid betyder lika massa']),
('kemi',6,'kemi-20-r36-extra-11','kemi-20-r36-extra-11-r259','vad kan hända med jästens näringsämnen när jäst arbetar i en deg','Socker kan omvandlas och bilda bland annat koldioxid som får degen att jäsa',array['Alla partiklar slutar röra sig','Socker kan omvandlas och bilda bland annat koldioxid som får degen att jäsa','Jästen gör degen till ren metall','Allt mjöl försvinner'],'vad kan hända med jästens näringsämnen när jäst arbetar i en deg','Socker kan omvandlas och bilda bland annat koldioxid som får degen att jäsa',array['Socker kan enbart lösas upp utan att jästens ämnesomsättning bildar några nya ämnen','Socker kan omvandlas och bilda bland annat koldioxid som får degen att jäsa','Socker kan omvandlas till rent syre som förbrukas direkt när degen expanderar','Socker kan enbart omvandlas till orörliga fasta partiklar utan att någon gas bildas']),
('samhallskunskap',3,'samhällskunskap-1-p10','samhällskunskap-1-p10-r259','vad bör den som leder klassrådet göra när två elever vill tala','Ge båda möjlighet att tala i tur och ordning',array['Bara välja sin vän','Rösta åt dem','Ge båda möjlighet att tala i tur och ordning','Avbryta båda direkt'],'vad bör den som leder klassrådet göra när två elever vill tala','Ge båda möjlighet att tala i tur och ordning',array['Ge den som pratar högst hela tiden resten av ordet','Ge bara en av eleverna ordet eftersom två bad om det','Ge båda möjlighet att tala i tur och ordning','Låta båda prata samtidigt även om ingen hör vad de säger']),
('matte',6,'matte-block-18-d4','matte-block-18-d4-r259','du ska förklara detta för en klasskamrat när två storheter ökar i samma förhållande talar man om vilket begrepp menas','proportionalitet',array['proportionalitet','symmetri','medelvärde','omkrets'],'en cyklist håller samma fart på 20 minuter cyklar hon 6 km hur långt cyklar hon på 50 minuter','15 km',array['12 km','18 km','30 km','15 km']),
('matte',6,'matte-block-18-d5','matte-block-18-d5-r259','vilket ämnesord beskriver följande när två storheter ökar i samma förhållande talar man om','proportionalitet',array['symmetri','medelvärde','proportionalitet','omkrets'],'tre likadana pennor kostar tillsammans 27 kr vilken beräkning ger priset för åtta pennor','27 ÷ 3 × 8',array['27 ÷ 3 × 8','27 × 3 ÷ 8','27 ÷ 8 × 3','27 + 8 − 3']),
('matte',6,'matte-18-p9','matte-18-p9-r259','du ska förklara detta för en klasskamrat ett tal mindre än noll kallas vilket begrepp menas','negativt tal',array['negativt tal','bråkform','positivt tal','primtal'],'temperaturen är 4 c den stiger 7 grader och sjunker sedan 5 grader vad visar termometern','−2 °C',array['−6 °C','2 °C','8 °C','−2 °C']),
('matte',6,'matte-18-p10','matte-18-p10-r259','vilket ämnesord beskriver följande ett tal mindre än noll kallas','negativt tal',array['bråkform','negativt tal','positivt tal','primtal'],'vilket tal ligger mellan 9 och 5 på tallinjen','−7',array['−7','−10','−4','7']),
('matte',6,'matte-block-19-d4','matte-block-19-d4-r259','du ska förklara detta för en klasskamrat ett heltal större än 1 som bara är delbart med 1 och sig självt är ett vilket begrepp menas','primtal',array['sammansatt tal','decimaltal','primtal','kvadrattal'],'vilket tal har exakt två positiva delare 1 och talet självt','29',array['21','27','33','29']),
('matte',6,'matte-block-19-d5','matte-block-19-d5-r259','vilket ämnesord beskriver följande ett heltal större än 1 som bara är delbart med 1 och sig självt är ett','primtal',array['primtal','decimaltal','kvadrattal','sammansatt tal'],'varför är talet 49 inte ett primtal','Det är delbart med 7.',array['Det är delbart med 7.','Det är udda.','Det är större än 10.','Det slutar på 9.']),
('matte',6,'matte-19-p9','matte-19-p9-r259','du ska förklara detta för en klasskamrat en bokstav som står för ett okänt eller varierande tal är en vilket begrepp menas','variabel',array['vinkel','kvot','koefficient','variabel'],'uttrycket 4n 3 beskriver antalet pärlor i ett mönster hur många pärlor finns om n 5','23',array['15','20','35','23']),
('matte',6,'matte-19-p10','matte-19-p10-r259','vilket ämnesord beskriver följande en bokstav som står för ett okänt eller varierande tal är en','variabel',array['koefficient','vinkel','variabel','kvot'],'en biobiljett kostar 95 kr vilket uttryck anger priset för x biljetter','95x',array['95x','95 + x','95 ÷ x','x − 95']),
('matte',6,'matte-block-20-d4','matte-block-20-d4-r259','du ska förklara detta för en klasskamrat ett påstående med likhet och ett okänt tal kallas vilket begrepp menas','ekvation',array['diagram','skala','ekvation','tabell'],'vilket värde på x gör likheten 3x 5 26 sann','7',array['5','9','13','7']),
('matte',6,'matte-block-20-d5','matte-block-20-d5-r259','vilket ämnesord beskriver följande ett påstående med likhet och ett okänt tal kallas','ekvation',array['ekvation','skala','tabell','diagram'],'vilken ekvation beskriver att tre lika dyra böcker och en frakt på 40 kr tillsammans kostar 250 kr','3x + 40 = 250',array['3x + 40 = 250','x + 3 + 40 = 250','3(x + 40) = 250','3x − 40 = 250']),
('matte',6,'matte-26-p4','matte-26-p4-r259','du ska förklara detta för en klasskamrat att skriva 1 5 meter som 150 centimeter är en vilket begrepp menas','enhetsomvandling',array['enhetsomvandling','ekvation','uppskattning','avrundning'],'en ledning är 2 4 m lång du klipper bort 65 cm hur lång är resten i centimeter','175 cm',array['185 cm','235 cm','305 cm','175 cm']),
('matte',6,'matte-26-p5','matte-26-p5-r259','vilket ämnesord beskriver följande att skriva 1 5 meter som 150 centimeter är en','enhetsomvandling',array['avrundning','ekvation','enhetsomvandling','uppskattning'],'en dunk innehåller 1 75 liter vatten hur många milliliter är det','1 750 ml',array['1 750 ml','175 ml','17 500 ml','1 075 ml']),
('matte',6,'matte-26-p9','matte-26-p9-r259','du ska förklara detta för en klasskamrat en kubiksida med sidan 1 cm har volymen en kubik vilket begrepp menas','centimeter',array['kilogram','meter','centimeter','liter'],'en låda är 5 cm lång 3 cm bred och 2 cm hög vilken volym har den','30 cm³',array['10 cm³','16 cm³','60 cm³','30 cm³']),
('matte',6,'matte-26-p10','matte-26-p10-r259','vilket ämnesord beskriver följande en kubiksida med sidan 1 cm har volymen en kubik','centimeter',array['liter','centimeter','kilogram','meter'],'vilken enhet är lämplig när du anger volymen av en liten kub som har sidan 2 cm','cm³',array['cm³','cm²','cm','g']),
('matte',6,'matte-31-p4','matte-31-p4-r259','du ska förklara detta för en klasskamrat skillnaden mellan 20 och 25 är 5 vilket begrepp menas','procentenheter',array['procent','procentenheter','decimaler','tiondelar'],'andelen som cyklar till skolan ökar från 30 till 42 hur många procentenheter ökar andelen','12 procentenheter',array['40 procentenheter','72 procentenheter','28 procentenheter','12 procentenheter']),
('matte',6,'matte-31-p5','matte-31-p5-r259','vilket ämnesord beskriver följande skillnaden mellan 20 och 25 är 5','procentenheter',array['tiondelar','procent','decimaler','procentenheter'],'en andel sjunker från 50 till 40 hur stor är minskningen i procentenheter','10 procentenheter',array['10 procentenheter','20 procentenheter','40 procentenheter','90 procentenheter']),
('matte',6,'matte-45-p2','matte-45-p2-r259','du ska förklara detta för en klasskamrat hur stor chans det är att något inträffar beskrivs med vilket begrepp menas','sannolikhet',array['sannolikhet','omkrets','area','proportionalitet'],'i en påse finns 3 röda 2 blå och 5 gröna kulor vilken är sannolikheten att dra en blå kula','1/5',array['1/2','2/5','3/10','1/5']),
('matte',6,'matte-45-p3','matte-45-p3-r259','vilket ämnesord beskriver följande hur stor chans det är att något inträffar beskrivs med','sannolikhet',array['proportionalitet','omkrets','sannolikhet','area'],'du kastar en vanlig sexsidig tärning två gånger vad är sannolikheten att båda gångerna få en sexa','1/36',array['1/36','1/6','1/12','1/3']),
('matte',3,'matte-2-p8','matte-2-p8-r259','du ska förklara detta för en klasskamrat multiplikation betyder att lika stora grupper läggs ihop vilket begrepp menas','multiplikation',array['addition','multiplikation','division','subtraktion'],'tre bord har fyra stolar var hur många stolar finns det sammanlagt','12',array['12','7','10','16']),
('matte',5,'matte-2-p8','matte-2-p8-r259','du ska förklara detta för en klasskamrat multiplikation betyder att lika stora grupper läggs ihop vilket begrepp menas','multiplikation',array['addition','multiplikation','division','subtraktion'],'tre bord har fyra stolar var hur många stolar finns det sammanlagt','12',array['12','7','10','16']),
('matte',3,'matte-g5-mirror-2-p-8','matte-g5-mirror-2-p-8-r259','du ska förklara detta för en klasskamrat multiplikation betyder att lika stora grupper läggs ihop vilket begrepp menas','multiplikation',array['addition','multiplikation','division','subtraktion'],'tre bord har fyra stolar var hur många stolar finns det sammanlagt','12',array['7','10','12','16']),
('matte',5,'matte-g5-mirror-2-p-8','matte-g5-mirror-2-p-8-r259','du ska förklara detta för en klasskamrat multiplikation betyder att lika stora grupper läggs ihop vilket begrepp menas','multiplikation',array['addition','multiplikation','division','subtraktion'],'tre bord har fyra stolar var hur många stolar finns det sammanlagt','12',array['7','10','12','16']),
('matte',3,'matte-2-p9','matte-2-p9-r259','vilket ämnesord beskriver följande multiplikation betyder att lika stora grupper läggs ihop','multiplikation',array['subtraktion','addition','division','multiplikation'],'vilket uttryck betyder samma sak som 6 6 6 6','4 × 6',array['6 + 4','4 × 6','4 × 4','6 × 6']),
('matte',5,'matte-2-p9','matte-2-p9-r259','vilket ämnesord beskriver följande multiplikation betyder att lika stora grupper läggs ihop','multiplikation',array['subtraktion','addition','division','multiplikation'],'vilket uttryck betyder samma sak som 6 6 6 6','4 × 6',array['6 + 4','4 × 6','4 × 4','6 × 6']),
('matte',3,'matte-g5-mirror-2-p-9','matte-g5-mirror-2-p-9-r259','vilket ämnesord beskriver följande multiplikation betyder att lika stora grupper läggs ihop','multiplikation',array['subtraktion','addition','division','multiplikation'],'vilket uttryck betyder samma sak som 6 6 6 6','4 × 6',array['6 + 4','4 × 4','6 × 6','4 × 6']),
('matte',5,'matte-g5-mirror-2-p-9','matte-g5-mirror-2-p-9-r259','vilket ämnesord beskriver följande multiplikation betyder att lika stora grupper läggs ihop','multiplikation',array['subtraktion','addition','division','multiplikation'],'vilket uttryck betyder samma sak som 6 6 6 6','4 × 6',array['6 + 4','4 × 4','6 × 6','4 × 6']),
('matte',3,'matte-10-p6','matte-10-p6-r259','du ska förklara detta för en klasskamrat ett tal som visar delar av en helhet kallas vilket begrepp menas','bråk',array['decimal','bråk','produkt','kvot'],'en kaka delas i åtta lika stora bitar två bitar äts upp hur stor del av kakan har ätits','2/8',array['2/8','6/8','2/6','8/2']),
('matte',5,'matte-10-p6','matte-10-p6-r259','du ska förklara detta för en klasskamrat ett tal som visar delar av en helhet kallas vilket begrepp menas','bråk',array['decimal','bråk','produkt','kvot'],'en kaka delas i åtta lika stora bitar två bitar äts upp hur stor del av kakan har ätits','2/8',array['2/8','6/8','2/6','8/2']),
('matte',3,'matte-g5-mirror-10-p-6','matte-g5-mirror-10-p-6-r259','du ska förklara detta för en klasskamrat ett tal som visar delar av en helhet kallas vilket begrepp menas','bråk',array['decimal','bråk','produkt','kvot'],'en kaka delas i åtta lika stora bitar två bitar äts upp hur stor del av kakan har ätits','2/8',array['6/8','2/6','2/8','8/2']),
('matte',5,'matte-g5-mirror-10-p-6','matte-g5-mirror-10-p-6-r259','du ska förklara detta för en klasskamrat ett tal som visar delar av en helhet kallas vilket begrepp menas','bråk',array['decimal','bråk','produkt','kvot'],'en kaka delas i åtta lika stora bitar två bitar äts upp hur stor del av kakan har ätits','2/8',array['6/8','2/6','2/8','8/2']),
('matte',3,'matte-10-p7','matte-10-p7-r259','vilket ämnesord beskriver följande ett tal som visar delar av en helhet kallas','bråk',array['kvot','decimal','produkt','bråk'],'en chokladkaka delas i fyra lika stora delar du får hälften av kakan hur många delar får du','2',array['1','2','3','4']),
('matte',5,'matte-10-p7','matte-10-p7-r259','vilket ämnesord beskriver följande ett tal som visar delar av en helhet kallas','bråk',array['kvot','decimal','produkt','bråk'],'en chokladkaka delas i fyra lika stora delar du får hälften av kakan hur många delar får du','2',array['1','2','3','4']),
('matte',3,'matte-g5-mirror-10-p-7','matte-g5-mirror-10-p-7-r259','vilket ämnesord beskriver följande ett tal som visar delar av en helhet kallas','bråk',array['kvot','decimal','produkt','bråk'],'en chokladkaka delas i fyra lika stora delar du får hälften av kakan hur många delar får du','2',array['1','3','4','2']),
('matte',5,'matte-g5-mirror-10-p-7','matte-g5-mirror-10-p-7-r259','vilket ämnesord beskriver följande ett tal som visar delar av en helhet kallas','bråk',array['kvot','decimal','produkt','bråk'],'en chokladkaka delas i fyra lika stora delar du får hälften av kakan hur många delar får du','2',array['1','3','4','2']),
('matte',3,'matte-11-p1','matte-11-p1-r259','du ska förklara detta för en klasskamrat att ersätta ett tal med ett närliggande enklare tal kallas vilket begrepp menas','avrundning',array['multiplikation','avrundning','symmetri','division'],'vilket tiotal ligger närmast 67','70',array['70','60','50','80']),
('matte',5,'matte-11-p1','matte-11-p1-r259','du ska förklara detta för en klasskamrat att ersätta ett tal med ett närliggande enklare tal kallas vilket begrepp menas','avrundning',array['multiplikation','avrundning','symmetri','division'],'vilket tiotal ligger närmast 67','70',array['70','60','50','80']),
('matte',3,'matte-g5-mirror-11-p-1','matte-g5-mirror-11-p-1-r259','du ska förklara detta för en klasskamrat att ersätta ett tal med ett närliggande enklare tal kallas vilket begrepp menas','avrundning',array['multiplikation','avrundning','symmetri','division'],'vilket tiotal ligger närmast 67','70',array['60','50','70','80']),
('matte',5,'matte-g5-mirror-11-p-1','matte-g5-mirror-11-p-1-r259','du ska förklara detta för en klasskamrat att ersätta ett tal med ett närliggande enklare tal kallas vilket begrepp menas','avrundning',array['multiplikation','avrundning','symmetri','division'],'vilket tiotal ligger närmast 67','70',array['60','50','70','80']),
('matte',3,'matte-11-p2','matte-11-p2-r259','vilket ämnesord beskriver följande att ersätta ett tal med ett närliggande enklare tal kallas','avrundning',array['division','multiplikation','symmetri','avrundning'],'du har 48 kr och vill uppskatta hur mycket pengar det är till närmaste tiotal vad blir det','50 kr',array['40 kr','50 kr','45 kr','60 kr']),
('matte',5,'matte-11-p2','matte-11-p2-r259','vilket ämnesord beskriver följande att ersätta ett tal med ett närliggande enklare tal kallas','avrundning',array['division','multiplikation','symmetri','avrundning'],'du har 48 kr och vill uppskatta hur mycket pengar det är till närmaste tiotal vad blir det','50 kr',array['40 kr','50 kr','45 kr','60 kr']),
('matte',3,'matte-g5-mirror-11-p-2','matte-g5-mirror-11-p-2-r259','vilket ämnesord beskriver följande att ersätta ett tal med ett närliggande enklare tal kallas','avrundning',array['division','multiplikation','symmetri','avrundning'],'du har 48 kr och vill uppskatta hur mycket pengar det är till närmaste tiotal vad blir det','50 kr',array['40 kr','45 kr','60 kr','50 kr']),
('matte',5,'matte-g5-mirror-11-p-2','matte-g5-mirror-11-p-2-r259','vilket ämnesord beskriver följande att ersätta ett tal med ett närliggande enklare tal kallas','avrundning',array['division','multiplikation','symmetri','avrundning'],'du har 48 kr och vill uppskatta hur mycket pengar det är till närmaste tiotal vad blir det','50 kr',array['40 kr','45 kr','60 kr','50 kr']),
('matte',3,'matte-23-p5','matte-23-p5-r259','du ska förklara detta för en klasskamrat en figur som kan delas i spegelbildslika delar har vilket begrepp menas','symmetri',array['volym','skala','omkrets','symmetri'],'en kvadrat viks längs en diagonal vad händer med de två halvorna','De passar exakt på varandra.',array['De passar exakt på varandra.','Den ena halvan blir större.','Båda halvorna blir cirklar.','Diagonalen delar inte kvadraten.']),
('matte',5,'matte-23-p5','matte-23-p5-r259','du ska förklara detta för en klasskamrat en figur som kan delas i spegelbildslika delar har vilket begrepp menas','symmetri',array['volym','skala','omkrets','symmetri'],'en kvadrat viks längs en diagonal vad händer med de två halvorna','De passar exakt på varandra.',array['De passar exakt på varandra.','Den ena halvan blir större.','Båda halvorna blir cirklar.','Diagonalen delar inte kvadraten.']),
('matte',3,'matte-g5-mirror-15-p-5','matte-g5-mirror-15-p-5-r259','du ska förklara detta för en klasskamrat en figur som kan delas i spegelbildslika delar har vilket begrepp menas','symmetri',array['volym','skala','omkrets','symmetri'],'en kvadrat viks längs en diagonal vad händer med de två halvorna','De passar exakt på varandra.',array['Den ena halvan blir större.','Båda halvorna blir cirklar.','De passar exakt på varandra.','Diagonalen delar inte kvadraten.']),
('matte',5,'matte-g5-mirror-15-p-5','matte-g5-mirror-15-p-5-r259','du ska förklara detta för en klasskamrat en figur som kan delas i spegelbildslika delar har vilket begrepp menas','symmetri',array['volym','skala','omkrets','symmetri'],'en kvadrat viks längs en diagonal vad händer med de två halvorna','De passar exakt på varandra.',array['Den ena halvan blir större.','Båda halvorna blir cirklar.','De passar exakt på varandra.','Diagonalen delar inte kvadraten.']),
('matte',3,'matte-23-p6','matte-23-p6-r259','vilket ämnesord beskriver följande en figur som kan delas i spegelbildslika delar har','symmetri',array['volym','symmetri','skala','omkrets'],'vilken bokstav har lodrät spegelsymmetri om den skrivs med raka linjer','A',array['F','A','L','R']),
('matte',5,'matte-23-p6','matte-23-p6-r259','vilket ämnesord beskriver följande en figur som kan delas i spegelbildslika delar har','symmetri',array['volym','symmetri','skala','omkrets'],'vilken bokstav har lodrät spegelsymmetri om den skrivs med raka linjer','A',array['F','A','L','R']),
('matte',3,'matte-g5-mirror-15-p-6','matte-g5-mirror-15-p-6-r259','vilket ämnesord beskriver följande en figur som kan delas i spegelbildslika delar har','symmetri',array['volym','symmetri','skala','omkrets'],'vilken bokstav har lodrät spegelsymmetri om den skrivs med raka linjer','A',array['F','L','R','A']),
('matte',5,'matte-g5-mirror-15-p-6','matte-g5-mirror-15-p-6-r259','vilket ämnesord beskriver följande en figur som kan delas i spegelbildslika delar har','symmetri',array['volym','symmetri','skala','omkrets'],'vilken bokstav har lodrät spegelsymmetri om den skrivs med raka linjer','A',array['F','L','R','A']),
('matte',3,'matte-23-p10','matte-23-p10-r259','du ska förklara detta för en klasskamrat enheten som ofta används för att mäta en vuxens massa är vilket begrepp menas','kilogram',array['meter','minut','liter','kilogram'],'en matkasse väger 3 kg och en annan 5 kg hur mycket väger de tillsammans','8 kg',array['8 kg','2 kg','15 kg','7 kg']),
('matte',5,'matte-23-p10','matte-23-p10-r259','du ska förklara detta för en klasskamrat enheten som ofta används för att mäta en vuxens massa är vilket begrepp menas','kilogram',array['meter','minut','liter','kilogram'],'en matkasse väger 3 kg och en annan 5 kg hur mycket väger de tillsammans','8 kg',array['8 kg','2 kg','15 kg','7 kg']),
('matte',3,'matte-g5-mirror-15-p-10','matte-g5-mirror-15-p-10-r259','du ska förklara detta för en klasskamrat enheten som ofta används för att mäta en vuxens massa är vilket begrepp menas','kilogram',array['meter','minut','liter','kilogram'],'en matkasse väger 3 kg och en annan 5 kg hur mycket väger de tillsammans','8 kg',array['2 kg','15 kg','8 kg','7 kg']),
('matte',5,'matte-g5-mirror-15-p-10','matte-g5-mirror-15-p-10-r259','du ska förklara detta för en klasskamrat enheten som ofta används för att mäta en vuxens massa är vilket begrepp menas','kilogram',array['meter','minut','liter','kilogram'],'en matkasse väger 3 kg och en annan 5 kg hur mycket väger de tillsammans','8 kg',array['2 kg','15 kg','8 kg','7 kg']),
('matte',3,'matte-24-p1','matte-24-p1-r259','vilket ämnesord beskriver följande enheten som ofta används för att mäta en vuxens massa är','kilogram',array['meter','kilogram','minut','liter'],'vilken massa är mest rimlig för en full liter vatten utan behållaren','1 kg',array['10 kg','1 kg','100 kg','1 g']),
('matte',5,'matte-24-p1','matte-24-p1-r259','vilket ämnesord beskriver följande enheten som ofta används för att mäta en vuxens massa är','kilogram',array['meter','kilogram','minut','liter'],'vilken massa är mest rimlig för en full liter vatten utan behållaren','1 kg',array['10 kg','1 kg','100 kg','1 g']),
('matte',3,'matte-g5-mirror-16-p-1','matte-g5-mirror-16-p-1-r259','vilket ämnesord beskriver följande enheten som ofta används för att mäta en vuxens massa är','kilogram',array['meter','kilogram','minut','liter'],'vilken massa är mest rimlig för en full liter vatten utan behållaren','1 kg',array['10 kg','100 kg','1 g','1 kg']),
('matte',5,'matte-g5-mirror-16-p-1','matte-g5-mirror-16-p-1-r259','vilket ämnesord beskriver följande enheten som ofta används för att mäta en vuxens massa är','kilogram',array['meter','kilogram','minut','liter'],'vilken massa är mest rimlig för en full liter vatten utan behållaren','1 kg',array['10 kg','100 kg','1 g','1 kg']),
('matte',3,'matte-24-p5','matte-24-p5-r259','du ska förklara detta för en klasskamrat en ordnad uppställning av uppgifter i rader och kolumner är en vilket begrepp menas','tabell',array['tabell','bråk','skala','vinkel'],'i en tabell står måndag 5 tisdag 7 och onsdag 4 utlånade böcker vilken dag lånades flest böcker','Tisdag',array['Tisdag','Måndag','Onsdag','Alla lika']),
('matte',5,'matte-24-p5','matte-24-p5-r259','du ska förklara detta för en klasskamrat en ordnad uppställning av uppgifter i rader och kolumner är en vilket begrepp menas','tabell',array['tabell','bråk','skala','vinkel'],'i en tabell står måndag 5 tisdag 7 och onsdag 4 utlånade böcker vilken dag lånades flest böcker','Tisdag',array['Tisdag','Måndag','Onsdag','Alla lika']),
('matte',3,'matte-g5-mirror-16-p-5','matte-g5-mirror-16-p-5-r259','du ska förklara detta för en klasskamrat en ordnad uppställning av uppgifter i rader och kolumner är en vilket begrepp menas','tabell',array['tabell','bråk','skala','vinkel'],'i en tabell står måndag 5 tisdag 7 och onsdag 4 utlånade böcker vilken dag lånades flest böcker','Tisdag',array['Måndag','Onsdag','Tisdag','Alla lika']),
('matte',5,'matte-g5-mirror-16-p-5','matte-g5-mirror-16-p-5-r259','du ska förklara detta för en klasskamrat en ordnad uppställning av uppgifter i rader och kolumner är en vilket begrepp menas','tabell',array['tabell','bråk','skala','vinkel'],'i en tabell står måndag 5 tisdag 7 och onsdag 4 utlånade böcker vilken dag lånades flest böcker','Tisdag',array['Måndag','Onsdag','Tisdag','Alla lika']),
('matte',3,'matte-24-p6','matte-24-p6-r259','vilket ämnesord beskriver följande en ordnad uppställning av uppgifter i rader och kolumner är en','tabell',array['vinkel','bråk','tabell','skala'],'en tabell visar 8 röda och 6 blå pennor hur många fler röda än blå pennor finns','2',array['14','2','6','8']),
('matte',5,'matte-24-p6','matte-24-p6-r259','vilket ämnesord beskriver följande en ordnad uppställning av uppgifter i rader och kolumner är en','tabell',array['vinkel','bråk','tabell','skala'],'en tabell visar 8 röda och 6 blå pennor hur många fler röda än blå pennor finns','2',array['14','2','6','8']),
('matte',3,'matte-g5-mirror-16-p-6','matte-g5-mirror-16-p-6-r259','vilket ämnesord beskriver följande en ordnad uppställning av uppgifter i rader och kolumner är en','tabell',array['vinkel','bråk','tabell','skala'],'en tabell visar 8 röda och 6 blå pennor hur många fler röda än blå pennor finns','2',array['14','6','8','2']),
('matte',5,'matte-g5-mirror-16-p-6','matte-g5-mirror-16-p-6-r259','vilket ämnesord beskriver följande en ordnad uppställning av uppgifter i rader och kolumner är en','tabell',array['vinkel','bråk','tabell','skala'],'en tabell visar 8 röda och 6 blå pennor hur många fler röda än blå pennor finns','2',array['14','6','8','2']),
('matte',3,'matte-38-p3','matte-38-p3-r259','du ska förklara detta för en klasskamrat division används för att dela lika stora delar vilket begrepp menas','division',array['division','omkrets','bråk','multiplikation'],'tolv äpplen delas lika mellan fyra barn hur många får varje barn','3',array['3','4','6','8']),
('matte',5,'matte-38-p3','matte-38-p3-r259','du ska förklara detta för en klasskamrat division används för att dela lika stora delar vilket begrepp menas','division',array['division','omkrets','bråk','multiplikation'],'tolv äpplen delas lika mellan fyra barn hur många får varje barn','3',array['3','4','6','8']),
('matte',3,'matte-g5-mirror-20-p-3','matte-g5-mirror-20-p-3-r259','du ska förklara detta för en klasskamrat division används för att dela lika stora delar vilket begrepp menas','division',array['division','omkrets','bråk','multiplikation'],'tolv äpplen delas lika mellan fyra barn hur många får varje barn','3',array['4','6','3','8']),
('matte',5,'matte-g5-mirror-20-p-3','matte-g5-mirror-20-p-3-r259','du ska förklara detta för en klasskamrat division används för att dela lika stora delar vilket begrepp menas','division',array['division','omkrets','bråk','multiplikation'],'tolv äpplen delas lika mellan fyra barn hur många får varje barn','3',array['4','6','3','8']),
('matte',3,'matte-38-p4','matte-38-p4-r259','vilket ämnesord beskriver följande division används för att dela lika stora delar','division',array['multiplikation','omkrets','division','bråk'],'du har 18 pärlor och gör armband med sex pärlor i varje hur många armband räcker pärlorna till','3',array['6','3','9','12']),
('matte',5,'matte-38-p4','matte-38-p4-r259','vilket ämnesord beskriver följande division används för att dela lika stora delar','division',array['multiplikation','omkrets','division','bråk'],'du har 18 pärlor och gör armband med sex pärlor i varje hur många armband räcker pärlorna till','3',array['6','3','9','12']),
('matte',3,'matte-g5-mirror-20-p-4','matte-g5-mirror-20-p-4-r259','vilket ämnesord beskriver följande division används för att dela lika stora delar','division',array['multiplikation','omkrets','division','bråk'],'du har 18 pärlor och gör armband med sex pärlor i varje hur många armband räcker pärlorna till','3',array['6','9','12','3']),
('matte',5,'matte-g5-mirror-20-p-4','matte-g5-mirror-20-p-4-r259','vilket ämnesord beskriver följande division används för att dela lika stora delar','division',array['multiplikation','omkrets','division','bråk'],'du har 18 pärlor och gör armband med sex pärlor i varje hur många armband räcker pärlorna till','3',array['6','9','12','3']),
('matte',3,'matte-41-p2','matte-41-p2-r259','du ska förklara detta för en klasskamrat omkrets är längden runt en figur vilket begrepp menas','omkrets',array['omkrets','volym','vinkel','area'],'en kvadrat har sidor som är 6 cm långa vad är omkretsen','24 cm',array['24 cm','12 cm','18 cm','36 cm']),
('matte',5,'matte-41-p2','matte-41-p2-r259','du ska förklara detta för en klasskamrat omkrets är längden runt en figur vilket begrepp menas','omkrets',array['omkrets','volym','vinkel','area'],'en kvadrat har sidor som är 6 cm långa vad är omkretsen','24 cm',array['24 cm','12 cm','18 cm','36 cm']),
('matte',3,'matte-g5-mirror-23-p-2','matte-g5-mirror-23-p-2-r259','du ska förklara detta för en klasskamrat omkrets är längden runt en figur vilket begrepp menas','omkrets',array['omkrets','volym','vinkel','area'],'en kvadrat har sidor som är 6 cm långa vad är omkretsen','24 cm',array['12 cm','18 cm','24 cm','36 cm']),
('matte',5,'matte-g5-mirror-23-p-2','matte-g5-mirror-23-p-2-r259','du ska förklara detta för en klasskamrat omkrets är längden runt en figur vilket begrepp menas','omkrets',array['omkrets','volym','vinkel','area'],'en kvadrat har sidor som är 6 cm långa vad är omkretsen','24 cm',array['12 cm','18 cm','24 cm','36 cm']),
('matte',3,'matte-41-p3','matte-41-p3-r259','vilket ämnesord beskriver följande omkrets är längden runt en figur','omkrets',array['area','volym','omkrets','vinkel'],'en rektangel har sidorna 7 m och 3 m hur långt är det runt rektangeln','20 m',array['10 m','20 m','21 m','14 m']),
('matte',5,'matte-41-p3','matte-41-p3-r259','vilket ämnesord beskriver följande omkrets är längden runt en figur','omkrets',array['area','volym','omkrets','vinkel'],'en rektangel har sidorna 7 m och 3 m hur långt är det runt rektangeln','20 m',array['10 m','20 m','21 m','14 m']),
('matte',3,'matte-g5-mirror-23-p-3','matte-g5-mirror-23-p-3-r259','vilket ämnesord beskriver följande omkrets är längden runt en figur','omkrets',array['area','volym','omkrets','vinkel'],'en rektangel har sidorna 7 m och 3 m hur långt är det runt rektangeln','20 m',array['10 m','21 m','14 m','20 m']),
('matte',5,'matte-g5-mirror-23-p-3','matte-g5-mirror-23-p-3-r259','vilket ämnesord beskriver följande omkrets är längden runt en figur','omkrets',array['area','volym','omkrets','vinkel'],'en rektangel har sidorna 7 m och 3 m hur långt är det runt rektangeln','20 m',array['10 m','21 m','14 m','20 m']),
('matte',3,'matte-41-p7','matte-41-p7-r259','du ska förklara detta för en klasskamrat måttet mellan två strålar som möts kallas vilket begrepp menas','vinkel',array['vinkel','yta','bråk','sida'],'vilken vinkel har hörnet på en vanlig rektangel','90°',array['90°','45°','180°','60°']),
('matte',5,'matte-41-p7','matte-41-p7-r259','du ska förklara detta för en klasskamrat måttet mellan två strålar som möts kallas vilket begrepp menas','vinkel',array['vinkel','yta','bråk','sida'],'vilken vinkel har hörnet på en vanlig rektangel','90°',array['90°','45°','180°','60°']),
('matte',3,'matte-g5-mirror-23-p-7','matte-g5-mirror-23-p-7-r259','du ska förklara detta för en klasskamrat måttet mellan två strålar som möts kallas vilket begrepp menas','vinkel',array['vinkel','yta','bråk','sida'],'vilken vinkel har hörnet på en vanlig rektangel','90°',array['45°','180°','90°','60°']),
('matte',5,'matte-g5-mirror-23-p-7','matte-g5-mirror-23-p-7-r259','du ska förklara detta för en klasskamrat måttet mellan två strålar som möts kallas vilket begrepp menas','vinkel',array['vinkel','yta','bråk','sida'],'vilken vinkel har hörnet på en vanlig rektangel','90°',array['45°','180°','90°','60°']),
('matte',3,'matte-41-p8','matte-41-p8-r259','vilket ämnesord beskriver följande måttet mellan två strålar som möts kallas','vinkel',array['sida','yta','vinkel','bråk'],'en visare pekar rakt uppåt och en annan rakt åt höger vilken är den mindre vinkeln mellan dem','90°',array['45°','90°','180°','360°']),
('matte',5,'matte-41-p8','matte-41-p8-r259','vilket ämnesord beskriver följande måttet mellan två strålar som möts kallas','vinkel',array['sida','yta','vinkel','bråk'],'en visare pekar rakt uppåt och en annan rakt åt höger vilken är den mindre vinkeln mellan dem','90°',array['45°','90°','180°','360°']),
('matte',3,'matte-g5-mirror-23-p-8','matte-g5-mirror-23-p-8-r259','vilket ämnesord beskriver följande måttet mellan två strålar som möts kallas','vinkel',array['sida','yta','vinkel','bråk'],'en visare pekar rakt uppåt och en annan rakt åt höger vilken är den mindre vinkeln mellan dem','90°',array['45°','180°','360°','90°']),
('matte',5,'matte-g5-mirror-23-p-8','matte-g5-mirror-23-p-8-r259','vilket ämnesord beskriver följande måttet mellan två strålar som möts kallas','vinkel',array['sida','yta','vinkel','bråk'],'en visare pekar rakt uppåt och en annan rakt åt höger vilken är den mindre vinkeln mellan dem','90°',array['45°','180°','360°','90°']),
('matte',3,'matte-42-p2','matte-42-p2-r259','du ska förklara detta för en klasskamrat enheten som passar för mängden mjölk i ett paket är vilket begrepp menas','liter',array['liter','centimeter','grad','kilogram'],'en flaska rymmer 1 liter du fyller tre sådana flaskor hur mycket vatten har du','3 liter',array['3 liter','1 liter','2 liter','6 liter']),
('matte',5,'matte-42-p2','matte-42-p2-r259','du ska förklara detta för en klasskamrat enheten som passar för mängden mjölk i ett paket är vilket begrepp menas','liter',array['liter','centimeter','grad','kilogram'],'en flaska rymmer 1 liter du fyller tre sådana flaskor hur mycket vatten har du','3 liter',array['3 liter','1 liter','2 liter','6 liter']),
('matte',3,'matte-g5-mirror-24-p-2','matte-g5-mirror-24-p-2-r259','du ska förklara detta för en klasskamrat enheten som passar för mängden mjölk i ett paket är vilket begrepp menas','liter',array['liter','centimeter','grad','kilogram'],'en flaska rymmer 1 liter du fyller tre sådana flaskor hur mycket vatten har du','3 liter',array['1 liter','2 liter','3 liter','6 liter']),
('matte',5,'matte-g5-mirror-24-p-2','matte-g5-mirror-24-p-2-r259','du ska förklara detta för en klasskamrat enheten som passar för mängden mjölk i ett paket är vilket begrepp menas','liter',array['liter','centimeter','grad','kilogram'],'en flaska rymmer 1 liter du fyller tre sådana flaskor hur mycket vatten har du','3 liter',array['1 liter','2 liter','3 liter','6 liter']),
('matte',3,'matte-42-p3','matte-42-p3-r259','vilket ämnesord beskriver följande enheten som passar för mängden mjölk i ett paket är','liter',array['kilogram','centimeter','liter','grad'],'vilken mängd är störst','2 liter',array['15 deciliter','2 liter','10 deciliter','5 deciliter']),
('matte',5,'matte-42-p3','matte-42-p3-r259','vilket ämnesord beskriver följande enheten som passar för mängden mjölk i ett paket är','liter',array['kilogram','centimeter','liter','grad'],'vilken mängd är störst','2 liter',array['15 deciliter','2 liter','10 deciliter','5 deciliter']),
('matte',3,'matte-g5-mirror-24-p-3','matte-g5-mirror-24-p-3-r259','vilket ämnesord beskriver följande enheten som passar för mängden mjölk i ett paket är','liter',array['kilogram','centimeter','liter','grad'],'vilken mängd är störst','2 liter',array['15 deciliter','10 deciliter','5 deciliter','2 liter']),
('matte',5,'matte-g5-mirror-24-p-3','matte-g5-mirror-24-p-3-r259','vilket ämnesord beskriver följande enheten som passar för mängden mjölk i ett paket är','liter',array['kilogram','centimeter','liter','grad'],'vilken mängd är störst','2 liter',array['15 deciliter','10 deciliter','5 deciliter','2 liter']),
('svenska',5,'svenska-10-p1','svenska-10-p1-r259','vad är en synonym till modig','tappert',array['försiktig','rädd','tappert','trött'],'vad är en synonym till modig','tapper',array['försiktig','rädd','tapper','trött']);

do $guard$
begin
 if exists(select 1 from aa_private.aa_question_catalog where revision='2.59') or exists(select 1 from aa_private.aa_diagnostic_checkpoints where revision='2.59') then raise exception 'Revision 2.59 already exists';end if;
 if exists(select 1 from quality_child_edits_259 e left join aa_private.aa_question_catalog q on q.revision='2.36' and (q.subject,q.grade,q.question_id)=(e.subject,e.grade,e.old_id)
  where q.question_id is null or (q.text_key,q.answer,q.options) is distinct from (e.old_key,e.old_answer,e.old_options)) then raise exception 'Historical source mismatch';end if;
 if exists(select 1 from quality_child_edits_259 e where not exists(select 1 from aa_private.aa_checkpoint_question_rules r where r.revision='2.36' and (r.subject,r.grade,r.question_id)=(e.subject,e.grade,e.old_id))) then raise exception 'Unscoped source question';end if;
end $guard$;
insert into aa_private.aa_diagnostic_checkpoints(revision,subject,grade,checkpoint_id,level_number)
select '2.59',c.subject,c.grade,c.checkpoint_id,c.level_number from aa_private.aa_diagnostic_checkpoints c
where c.revision='2.36' and exists(select 1 from quality_child_edits_259 e where (e.subject,e.grade)=(c.subject,c.grade));
insert into aa_private.aa_question_catalog(revision,subject,grade,question_id,text_key,answer,options)
select '2.59',q.subject,q.grade,coalesce(e.new_id,q.question_id),coalesce(e.new_key,q.text_key),coalesce(e.new_answer,q.answer),coalesce(e.new_options,q.options)
from aa_private.aa_question_catalog q left join quality_child_edits_259 e on (e.subject,e.grade,e.old_id)=(q.subject,q.grade,q.question_id)
where q.revision='2.36' and exists(select 1 from quality_child_edits_259 x where (x.subject,x.grade)=(q.subject,q.grade));
insert into aa_private.aa_checkpoint_question_rules(revision,subject,grade,checkpoint_id,question_id)
select '2.59',r.subject,r.grade,r.checkpoint_id,coalesce(e.new_id,r.question_id)
from aa_private.aa_checkpoint_question_rules r left join quality_child_edits_259 e on (e.subject,e.grade,e.old_id)=(r.subject,r.grade,r.question_id)
where r.revision='2.36' and exists(select 1 from quality_child_edits_259 x where (x.subject,x.grade)=(r.subject,r.grade));
do $guard$
begin
 if exists(select 1 from quality_child_edits_259 e where not exists(select 1 from aa_private.aa_question_catalog q where q.revision='2.59' and (q.subject,q.grade,q.question_id)=(e.subject,e.grade,e.new_id))) then raise exception 'Missing replacement';end if;
 if exists(select 1 from quality_child_edits_259 e join aa_private.aa_question_catalog q on q.revision='2.59' and (q.subject,q.grade,q.question_id)=(e.subject,e.grade,e.old_id)) then raise exception 'Old question remains active in new revision';end if;
 if exists(select 1 from (select distinct subject,grade from quality_child_edits_259) e where
  (select count(*) from aa_private.aa_question_catalog q where q.revision='2.36' and (q.subject,q.grade)=(e.subject,e.grade))<>
  (select count(*) from aa_private.aa_question_catalog q where q.revision='2.59' and (q.subject,q.grade)=(e.subject,e.grade))
  or (select count(*) from aa_private.aa_checkpoint_question_rules r where r.revision='2.36' and (r.subject,r.grade)=(e.subject,e.grade))<>
  (select count(*) from aa_private.aa_checkpoint_question_rules r where r.revision='2.59' and (r.subject,r.grade)=(e.subject,e.grade))) then raise exception 'Question/rule count changed';end if;
end $guard$;

-- Draft only; one transaction, review before applying.
create table aa_league.quality_superseded_259(
 old_id text primary key references aa_league.questions(id),
 new_id text not null unique references aa_league.questions(id)
);
alter table aa_league.quality_superseded_259 enable row level security;
revoke all on aa_league.quality_superseded_259 from public,anon,authenticated;
create temporary table quality_adult_edits_259(
 old_id text primary key,new_id text unique,level_id text,base_id text,subject text,
 prompt text,old_answer text,old_options text[],new_options text[],explanation text
) on commit drop;
insert into quality_adult_edits_259 values
('adult-kemi-04-q01','adult-kemi-04-q01-r259','adult-kemi-04','adult-kemi-04-q01','kemi','Vad betecknar pH ungefär i en utspädd vattenlösning?','Negativa tiologaritmen av vätejonaktiviteten',array['Protonmottagare','Negativa tiologaritmen av vätejonaktiviteten','Amfolyt','pH sjunker en enhet'],array['Negativa tiologaritmen av hydroxidjonaktiviteten','Negativa tiologaritmen av vätejonaktiviteten','Tiologaritmen av förhållandet mellan vätejonaktivitet och hydroxidjonaktivitet','Negativa naturliga logaritmen av vätejonaktiviteten'],'Lägre pH betyder högre vätejonaktivitet.'),
('adult-biologi-02-q02','adult-biologi-02-q02-r259','adult-biologi-02','adult-biologi-02-q02','biologi','Vad är genotyp?','En individs genetiska sammansättning vid ett eller flera loci',array['En individs genetiska sammansättning vid ett eller flera loci','Mutation','RNA bildas med DNA som mall','Heterozygot'],array['En individs genetiska sammansättning vid ett eller flera loci','En individs observerbara egenskaper till följd av gener och miljö','En populations fördelning av allelfrekvenser över flera generationer','En förändring i DNA-sekvensen vid ett eller flera loci'],'Fenotypen påverkas ofta också av miljön.'),
('adult-biologi-06-q01','adult-biologi-06-q01-r259','adult-biologi-06','adult-biologi-06-q01','biologi','Vad skiljer bakterier från typiska eukaryota celler?','Bakterier saknar membranomsluten cellkärna',array['Bakterier saknar membranomsluten cellkärna','Kapsel','Svampar','En värdcell'],array['Bakterier saknar membranomsluten cellkärna','Bakterier saknar alltid ribosomer för att tillverka protein','Bakterier har alltid arvsmassa innesluten i mitokondrier','Bakterier har alltid flera membranomslutna cellkärnor'],'Deras DNA finns i cytoplasmans nukleoid.'),
('adult-biologi-07-q11','adult-biologi-07-q11-r259','adult-biologi-07','adult-biologi-07-q11','biologi','Varför är fosfolipider amfifila?','De har både hydrofil och hydrofob del',array['Klyvöppningar','Glykolys','De har både hydrofil och hydrofob del','ATP'],array['De har två vattenlösliga delar och saknar opolära kedjor','De är helt opolära och saknar laddningsbara eller polära grupper','De har både hydrofil och hydrofob del','De består enbart av hydrofila sockergrupper utan lipidkedjor'],'Det möjliggör spontana membranstrukturer.'),
('adult-biologi-08-q05','adult-biologi-08-q05-r259','adult-biologi-08','adult-biologi-08-q05','biologi','Vad är en confounder?','En bakomliggande faktor som kan förvränga sambandet',array['Hypotes','Placebogrupp','Gelelektrofores','En bakomliggande faktor som kan förvränga sambandet'],array['En mellanliggande faktor som ligger i orsakskedjan från exponering till utfall','En effektmodifierare som ändrar sambandet mellan exponering och utfall','Ett slumpmässigt mätfel som uppstår oberoende av både exponering och utfall','En bakomliggande faktor som kan förvränga sambandet'],'Den kan vara kopplad till både exponering och utfall.'),
('adult-samhallskunskap-05-q01-a47','adult-samhallskunskap-05-q01-a47-r259','adult-samhallskunskap-05','adult-samhallskunskap-05-q01','samhallskunskap','Vilken skillnad finns mellan Europeiska rådet och Europeiska unionens råd?','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar',array['Det senare är en europeisk domstol','Det förra beslutar om FN:s budget','Båda består av exakt samma personer','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar'],array['Det förra samlar medlemsstaternas ministrar, det senare stats- och regeringscheferna','Det förra består av EU-domstolens domare, det senare av Europaparlamentets ledamöter','Det förra samlar EU-kommissionens ledamöter, det senare medlemsstaternas centralbankschefer','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar'],'Organen har olika deltagare och uppgifter även om namnen liknar varandra.'),
('adult-allmanbildning-12-q08','adult-allmanbildning-12-q08-r259','adult-allmanbildning-12','adult-allmanbildning-12-q08','allmanbildning','Vad är ett skjutmått främst avsett för?','Mätning av bland annat yttre, inre och djupmått',array['Beläggning med zink','Fräsning','Svarvning','Mätning av bland annat yttre, inre och djupmått'],array['Mätning av ytjämnhet och mikroskopiska repor på material','Mätning av vinkelavvikelser och vinkellägen hos plana ytor','Mätning av vridmoment och rotationskraft hos skruvförband','Mätning av bland annat yttre, inre och djupmått'],'Verktyget har käftar och ofta en djupmätare.'),
('adult-historia-04-q01-a47','adult-historia-04-q01-a47-r259','adult-historia-04','adult-historia-04-q01','historia','Vilket dokument antogs 1789 under franska revolutionen och formulerade medborgerliga rättigheter?','Förklaringen om människans och medborgarens rättigheter',array['Förklaringen om människans och medborgarens rättigheter','Wienkongressens slutakt','Magna Carta','Versaillesfördraget'],array['Förklaringen om människans och medborgarens rättigheter','Förklaringen om kvinnans och medborgarinnans rättigheter','Deklarationen om den amerikanska självständigheten','Förenta staternas tillägg om medborgerliga rättigheter'],'Dokumentet uttryckte bland annat frihet och rättslig jämlikhet.');

do $guard$
begin
 if exists(select from quality_adult_edits_259 e left join aa_league.questions q on q.id=e.old_id
  left join aa_league.questions base on base.id=e.base_id
  left join aa_league.weekly_pool p on p.id=e.old_id
  where q.id is null or base.id is null or base.variant_of is not null or p.id is null
  or (q.level_id,coalesce(q.variant_of,q.id),q.answer,q.options,p.subject,p.prompt,p.answer,p.options)
   is distinct from (e.level_id,e.base_id,e.old_answer,e.old_options,e.subject,e.prompt,e.old_answer,e.old_options))
 then raise exception 'Historical league/weekly source mismatch';end if;
 if exists(select from quality_adult_edits_259 e join aa_league.questions r on r.variant_of=e.old_id and r.review_kind='replacement') then raise exception 'Source already superseded';end if;
end $guard$;
insert into aa_league.questions(id,level_id,answer,options,variant_of,review_kind)
select e.new_id,e.level_id,e.old_answer,e.new_options,e.base_id,coalesce(q.review_kind,'replacement')
from quality_adult_edits_259 e join aa_league.questions q on q.id=e.old_id;
insert into aa_league.weekly_pool(id,subject,prompt,options,answer,explanation)
select new_id,subject,prompt,new_options,old_answer,explanation from quality_adult_edits_259;
insert into aa_league.quality_superseded_259(old_id,new_id)
select old_id,new_id from quality_adult_edits_259;
create or replace function aa_league.weekly_question_ids(w date) returns text[]
language sql stable set search_path='' as $$
 with legacy as (
  select p.id,p.subject,row_number() over(partition by p.subject order by md5('weekly-v1:'||p.id),p.id) n,
    count(*) over(partition by p.subject) c
  from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id where q.variant_of is null
 ), eligible as (
  select p.id,p.subject
  from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id
  where not exists(select 1 from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement')
  and not exists(select 1 from aa_league.quality_superseded_259 x where x.old_id=q.id)
 ), revised as (
  select e.id,e.subject,row_number() over(partition by e.subject order by
    case when exists(select 1 from legacy l where l.id=e.id and l.n=1) then 1 else 0 end,
    md5('weekly-v2:'||e.id),e.id) n,count(*) over(partition by e.subject) c
  from eligible e
 ), picked as (
  select id,subject from legacy where w<date '2026-12-28' and n=1+(((w-date '2026-12-21')/7%c)+c)%c
  union all
  select id,subject from revised where w>=date '2026-12-28' and n=1+(((w-date '2026-12-28')/7%c)+c)%c
 )
 select coalesce((select question_ids from aa_league.weekly_rounds where week=w),
    (select array_agg(id order by md5(w::text||':'||subject),subject) from picked))
$$;

-- Draft: run in transaction; after separate server/league revisions, before new client activated.
alter table aa_league.duel_catalog add column active boolean not null default true;
alter table aa_private.fm_catalog add column active boolean not null default true;
create temporary table quality_game_edits_259(
 grade smallint,old_id text,new_id text,subject text,tier integer,old_group text,new_group text,old_prompt text,old_answer text,old_options text[],new_prompt text,new_answer text,new_options text[],explanation text,family boolean,adult boolean,primary key(grade,old_id),unique(grade,new_id)
) on commit drop;
insert into quality_game_edits_259 values
(3,'matte-2-p8','matte-2-p8-r259','matte',1,'407d9cb6646a3064','r259-04aaaf8f8700ab27','Du ska förklara detta för en klasskamrat: Multiplikation betyder att lika stora grupper läggs ihop. Vilket begrepp menas?','multiplikation',array['addition','multiplikation','division','subtraktion'],'Tre bord har fyra stolar var. Hur många stolar finns det sammanlagt?','12',array['12','7','10','16'],'Tre lika stora grupper med fyra stolar ger 3 × 4 = 12.',true,false),
(3,'matte-2-p9','matte-2-p9-r259','matte',1,'00da7152d8261335','r259-53774ffa94ce1e48','Vilket ämnesord beskriver följande? Multiplikation betyder att lika stora grupper läggs ihop.','multiplikation',array['subtraktion','addition','division','multiplikation'],'Vilket uttryck betyder samma sak som 6 + 6 + 6 + 6?','4 × 6',array['6 + 4','4 × 6','4 × 4','6 × 6'],'Talet 6 läggs ihop fyra gånger. Det kan skrivas 4 × 6.',true,false),
(3,'matte-11-p1','matte-11-p1-r259','matte',2,'1c3ec64cd1b1ac03','r259-7c6fd1b49ecbee84','Du ska förklara detta för en klasskamrat: Att ersätta ett tal med ett närliggande enklare tal kallas … Vilket begrepp menas?','avrundning',array['multiplikation','avrundning','symmetri','division'],'Vilket tiotal ligger närmast 67?','70',array['70','60','50','80'],'67 ligger tre steg från 70 men sju steg från 60.',true,false),
(3,'matte-23-p6','matte-23-p6-r259','matte',2,'e194ed6d0d6d0c4f','r259-3ac9771e28ab0540','Vilket ämnesord beskriver följande? En figur som kan delas i spegelbildslika delar har …','symmetri',array['volym','symmetri','skala','omkrets'],'Vilken bokstav har lodrät spegelsymmetri om den skrivs med raka linjer?','A',array['F','A','L','R'],'En lodrät linje genom mitten av ett symmetriskt skrivet A delar det i två spegelbilder.',true,false),
(3,'matte-24-p5','matte-24-p5-r259','matte',3,'92f5c5d9251fc194','r259-c39d56f39405065d','Du ska förklara detta för en klasskamrat: En ordnad uppställning av uppgifter i rader och kolumner är en … Vilket begrepp menas?','tabell',array['tabell','bråk','skala','vinkel'],'I en tabell står måndag 5, tisdag 7 och onsdag 4 utlånade böcker. Vilken dag lånades flest böcker?','Tisdag',array['Tisdag','Måndag','Onsdag','Alla lika'],'Jämför talen 5, 7 och 4. Sju är störst.',true,false),
(3,'matte-24-p6','matte-24-p6-r259','matte',3,'3284b7f33e0d7d1b','r259-6c2dd4ef954724e3','Vilket ämnesord beskriver följande? En ordnad uppställning av uppgifter i rader och kolumner är en …','tabell',array['vinkel','bråk','tabell','skala'],'En tabell visar 8 röda och 6 blå pennor. Hur många fler röda än blå pennor finns?','2',array['14','2','6','8'],'För att hitta skillnaden subtraherar du 6 från 8.',true,false),
(3,'matte-38-p3','matte-38-p3-r259','matte',3,'72017ce31638b7df','r259-1f110d12f0c15fee','Du ska förklara detta för en klasskamrat: Division används för att dela lika stora delar. Vilket begrepp menas?','division',array['division','omkrets','bråk','multiplikation'],'Tolv äpplen delas lika mellan fyra barn. Hur många får varje barn?','3',array['3','4','6','8'],'Dela 12 i 4 lika stora grupper: 12 ÷ 4 = 3.',true,false),
(3,'geografi-23-p1','geografi-23-p1-r259','geografi',2,'348626081ed2afb3','348626081ed2afb3','Vad är skillnaden mellan väder och klimat?','Väder är kortsiktigt; klimat beskriver mönster över lång tid',array['Väder är kortsiktigt; klimat beskriver mönster över lång tid','De betyder samma sak','Klimat ändras varje minut','Väder beskriver bara vind'],'Vad är skillnaden mellan väder och klimat?','Väder är kortsiktigt; klimat beskriver mönster över lång tid',array['Väder är kortsiktigt; klimat beskriver mönster över lång tid','Väder beskriver mönster över lång tid; klimat beskriver vad som händer just nu.','Väder beskriver enbart nederbörd; klimat beskriver enbart temperatur.','Väder gäller bara städer; klimat gäller bara stora hav och kontinenter.'],'Klimat bygger på vädermönster under lång tid.',true,false),
(3,'geografi-block-2-d2-r30','geografi-block-2-d2-r30-r259','geografi',3,'a1cddb0bcf2bbab2','a1cddb0bcf2bbab2','En kartpil pekar åt norr men kartan hålls upp och ned. Vad måste du göra?','Vända kartan så pilen stämmer med riktningen',array['Rita om alla hus','Byta namn på norr','Ignorera pilen','Vända kartan så pilen stämmer med riktningen'],'En kartpil pekar åt norr men kartan hålls upp och ned. Vad måste du göra?','Vända kartan så pilen stämmer med riktningen',array['Vända kartan så att pilen pekar mot söder','Hålla kartan så att närmaste väg alltid pekar uppåt','Vända kartan så att pilen pekar åt det håll du går','Vända kartan så pilen stämmer med riktningen'],'Kartans riktning måste kopplas till verkligheten.',true,false),
(3,'historia-22-p2-r31','historia-22-p2-r31-r259','historia',2,'c0be31d89f7c6a75','c0be31d89f7c6a75','Vilken uppgift kunde en bonde utföra på våren före moderna traktorer?','Så frön och plöja med hjälp av djur eller handredskap',array['Programmera en robot','Sälja tågbiljetter','Tillverka mobiltelefoner','Så frön och plöja med hjälp av djur eller handredskap'],'Vilken uppgift kunde en bonde utföra på våren före moderna traktorer?','Så frön och plöja med hjälp av djur eller handredskap',array['Skörda trädens mogna äpplen och lägga dem i vinterförråd','Tröska hela årets mogna säd och packa den i säckar','Bärga årets mogna råg från åkern inför vinterförvaringen','Så frön och plöja med hjälp av djur eller handredskap'],'Bönder förberedde jorden och sådde för att få skörd.',true,false),
(3,'religion-14-p1-r32','religion-14-p1-r32-r259','religion',1,'8c9647d33d2a5d36','8c9647d33d2a5d36','Vad betyder ordet samvete?','Känslan eller tanken om vad som är rätt och fel',array['En typ av skolbänk','Känslan eller tanken om vad som är rätt och fel','Bara en reglerad rast','Namnet på en högtid'],'Vad betyder ordet samvete?','Känslan eller tanken om vad som är rätt och fel',array['Förmågan att komma ihåg viktiga datum från förr.','Känslan eller tanken om vad som är rätt och fel','Känslan av att vara trött efter att ha sprungit länge.','Förmågan att avgöra hur långt det är till en plats.'],'Samvetet kan hjälpa oss fundera över våra handlingar.',true,false),
(3,'religion-25-p7','religion-25-p7-r259','religion',2,'fca2c91d55a1b354','fca2c91d55a1b354','Vilket påstående om muslimer är mest korrekt?','Muslimer har olika traditioner och sätt att praktisera sin tro',array['Alla lever exakt likadant','Ingen muslim ber','Alla bor i samma land','Muslimer har olika traditioner och sätt att praktisera sin tro'],'Vilket påstående om muslimer är mest korrekt?','Muslimer har olika traditioner och sätt att praktisera sin tro',array['Muslimer över hela världen firar alla högtider på exakt samma sätt','Muslimer i alla länder använder samma språk i alla vardagssamtal','Muslimer måste tillhöra samma religiösa inriktning över hela världen','Muslimer har olika traditioner och sätt att praktisera sin tro'],'Muslimer är en mångfacetterad grupp.',true,false),
(3,'religion-1-p1','religion-1-p1-r259','religion',3,'cd56b251fd9666a6','cd56b251fd9666a6','Vad kan en religiös högtid vara?','En särskild dag som firas inom en religion',array['En karta över vägar','En sorts väder','En matematisk regel','En särskild dag som firas inom en religion'],'Vad kan en religiös högtid vara?','En särskild dag som firas inom en religion',array['En vanlig skoldag med den vanliga undervisningen','En regel om hur man räknar tiden i en kalender','En dag som bara betecknar början på en ny månad','En särskild dag som firas inom en religion'],'Religiösa högtider kan ha särskild betydelse för dem som firar dem.',true,false),
(3,'religion-1-p3','religion-1-p3-r259','religion',3,'94c13cf1b626c171','94c13cf1b626c171','Vad är en tradition?','Något människor brukar göra och föra vidare',array['Enbart en lag','Något människor brukar göra och föra vidare','En sorts väderkarta','En matematisk regel'],'Vad är en tradition?','Något människor brukar göra och föra vidare',array['Något som en person gör en enda gång utan att föra det vidare.','Något människor brukar göra och föra vidare','Något som måste bestämmas i lag innan en familj får göra det.','Något som människor alltid gör på exakt samma sätt i alla länder.'],'Traditioner kan föras vidare i familjer, grupper och samhällen.',true,false),
(3,'religion-4-p6-r32','religion-4-p6-r32-r259','religion',3,'849d6d049495bcf6','849d6d049495bcf6','Vad är en myt i religionskunskap?','En traditionell berättelse om exempelvis gudar eller världens ursprung',array['En traditionell berättelse om exempelvis gudar eller världens ursprung','En vanlig inköpslista','Enbart en tidningsannons','Ett räknesätt'],'Vad är en myt i religionskunskap?','En traditionell berättelse om exempelvis gudar eller världens ursprung',array['En traditionell berättelse om exempelvis gudar eller världens ursprung','En lista över historiska datum som inte berättar något om deras innebörd','En instruktion som enbart visar hur en viss byggnad ska konstrueras','En tabell över vilka dagar som har flest timmar med solljus'],'Myter kan ha religiös och kulturell betydelse.',true,false),
(3,'religion-5-p5-r32','religion-5-p5-r32-r259','religion',3,'cd9f3ac3c4d21dd4','cd9f3ac3c4d21dd4','Vad är en noaidi eller nåjd i äldre samiska traditioner?','En person med en särskild religiös roll',array['En sorts byggnad','En person med en särskild religiös roll','En högtidsmåltid','Ett årstidstecken'],'Vad är en noaidi eller nåjd i äldre samiska traditioner?','En person med en särskild religiös roll',array['En grupp släktingar som samlas vid ett gemensamt fiske','En person med en särskild religiös roll','En särskild sorts redskap som används för att sy kläder','En benämning på ett område där en familj bor'],'Nåjden förknippas med religiösa handlingar i äldre samisk religion.',true,false),
(3,'religion-15-p6-r32','religion-15-p6-r32-r259','religion',4,'1a1f0a000d7e264e','1a1f0a000d7e264e','Vad är en liknelse när Jesus berättar en sådan?','En kort berättelse som hjälper lyssnaren förstå ett budskap',array['En exakt karta','En kort berättelse som hjälper lyssnaren förstå ett budskap','En lista över kungar','En sång utan ord'],'Vad är en liknelse när Jesus berättar en sådan?','En kort berättelse som hjälper lyssnaren förstå ett budskap',array['En uppräkning av alla orter Jesus besökte under sina resor','En kort berättelse som hjälper lyssnaren förstå ett budskap','En instruktion för att mäta längden på en väg mellan två städer','En lista över namn utan någon berättelse eller lärdom'],'Jesus använder liknelser för att förmedla tankar om livet.',true,false),
(3,'biology-repeatfix-g3-1','biology-repeatfix-g3-1-r259','biologi',1,'c4b6c04dfbad911b','c4b6c04dfbad911b','Vad visar en enkel näringskedja?','Hur energi förs vidare när organismer äter varandra',array['Hur berg bildas','Hur vatten kokar','Hur månen rör sig','Hur energi förs vidare när organismer äter varandra'],'Vad visar en enkel näringskedja?','Hur energi förs vidare när organismer äter varandra',array['Hur olika djur är ordnade efter hur stora de är.','Hur vatten rör sig mellan hav, moln och land.','Hur olika växter är ordnade efter när de blommar.','Hur energi förs vidare när organismer äter varandra'],'En näringskedja visar hur energi förs vidare från en organism till nästa, till exempel gräs → hare → räv.',true,false),
(3,'fysik-21-r35-extra-11','fysik-21-r35-extra-11-r259','fysik',5,'63f7cc2ecb2b693c','63f7cc2ecb2b693c','Vilken slutsats passar när ett träblock flyter men en lika stor järnbit sjunker?','Materialets egenskaper spelar roll för om föremålet flyter',array['Storlek ensam avgör alltid','Materialets egenskaper spelar roll för om föremålet flyter','Trä har ingen vikt','Vattnet drar bara i järn'],'Vilken slutsats passar när ett träblock flyter men en lika stor järnbit sjunker?','Materialets egenskaper spelar roll för om föremålet flyter',array['Materialets färg bestämmer alltid om föremålet sjunker eller flyter','Materialets egenskaper spelar roll för om föremålet flyter','Föremålets volym ensam avgör om föremålet sjunker eller flyter','Vattnet påverkar bara metaller och ger ingen lyftkraft åt trä'],'Föremål med samma volym kan ha olika massa och densitet.',true,false),
(3,'fysik-21-r35-extra-9','fysik-21-r35-extra-9-r259','fysik',5,'a4d5c2741f1281c8','a4d5c2741f1281c8','Hur tar du reda på om en metallbricka är magnetisk?','Håll en magnet nära och observera om den dras dit',array['Se om den är blank','Håll en magnet nära och observera om den dras dit','Mät brickans bredd','Känn om den är kall'],'Hur tar du reda på om en metallbricka är magnetisk?','Håll en magnet nära och observera om den dras dit',array['Håll en linjal nära och se om brickans längd förändras','Håll en magnet nära och observera om den dras dit','Håll en lampa nära och se om brickan reflekterar ljuset','Håll brickan bredvid en träbit och jämför deras färger'],'Alla metaller dras inte till en vanlig magnet, så det behöver undersökas.',true,false),
(3,'kemi-4-p2-r36','kemi-4-p2-r36-r259','kemi',1,'a6f9230536e7a479','a6f9230536e7a479','Vad gör du först om du vill veta om ett material flyter?','Formulera vad du vill undersöka och observera materialet i vatten med en vuxen',array['Skriv ett resultat utan att testa','Formulera vad du vill undersöka och observera materialet i vatten med en vuxen','Bestäm att alla saker flyter','Mät materialets färg med en linjal'],'Vad gör du först om du vill veta om ett material flyter?','Formulera vad du vill undersöka och observera materialet i vatten med en vuxen',array['Bestämma i förväg att alla material flyter och sedan skriva det som resultat','Formulera vad du vill undersöka och observera materialet i vatten med en vuxen','Jämföra materialens färg och anta att föremål med lika färg flyter på samma sätt','Mäta materialets längd och bestämma att längre föremål alltid flyter på vatten'],'Ett försök börjar med en fråga som det går att undersöka.',true,false),
(3,'kemi-13-p2-r36','kemi-13-p2-r36-r259','kemi',2,'f7b180b6640c5482','f7b180b6640c5482','Vilket material behöver man bearbeta för att framställa en järnprodukt?','Järnhaltig malm eller återvunnet järn',array['Järnhaltig malm eller återvunnet järn','Vattenånga','Rent sandpapper','Torrt bröd'],'Vilket material behöver man bearbeta för att framställa en järnprodukt?','Järnhaltig malm eller återvunnet järn',array['Järnhaltig malm eller återvunnet järn','Kopparhaltig malm eller återvunnen ren koppar','Aluminiumhaltig malm eller återvunnet rent aluminium','Zinkhaltig malm eller återvunnen ren zink'],'Metall kan utvinnas ur malm eller återvinnas från tidigare produkter.',true,false),
(3,'kemi-14-p8-r36','kemi-14-p8-r36-r259','kemi',5,'1032073f5cbda196','1032073f5cbda196','Vilket material passar ofta som botten på en lätt engångspapperspåse?','Stadigt papper anpassat för belastningen',array['Lös jord','Stadigt papper anpassat för belastningen','Torrt salt','Vattenånga'],'Vilket material passar ofta som botten på en lätt engångspapperspåse?','Stadigt papper anpassat för belastningen',array['Tunt silkespapper som lätt går sönder vid belastning','Stadigt papper anpassat för belastningen','Löst pappersdamm som inte håller ihop vid belastning','Mjukt papper som redan har rivits i små lösa bitar'],'Papperets styrka och konstruktion hjälper påsen bära föremål.',true,false),
(5,'matte-g5-mirror-2-p-8','matte-g5-mirror-2-p-8-r259','matte',1,'407d9cb6646a3064','r259-04aaaf8f8700ab27','Du ska förklara detta för en klasskamrat: Multiplikation betyder att lika stora grupper läggs ihop. Vilket begrepp menas?','multiplikation',array['addition','multiplikation','division','subtraktion'],'Tre bord har fyra stolar var. Hur många stolar finns det sammanlagt?','12',array['7','10','12','16'],'Tre lika stora grupper med fyra stolar ger 3 × 4 = 12.',true,false),
(5,'matte-g5-mirror-2-p-9','matte-g5-mirror-2-p-9-r259','matte',1,'00da7152d8261335','r259-53774ffa94ce1e48','Vilket ämnesord beskriver följande? Multiplikation betyder att lika stora grupper läggs ihop.','multiplikation',array['subtraktion','addition','division','multiplikation'],'Vilket uttryck betyder samma sak som 6 + 6 + 6 + 6?','4 × 6',array['6 + 4','4 × 4','6 × 6','4 × 6'],'Talet 6 läggs ihop fyra gånger. Det kan skrivas 4 × 6.',true,false),
(5,'matte-g5-mirror-10-p-6','matte-g5-mirror-10-p-6-r259','matte',2,'b96925bc33506563','r259-70abed93bc27e9f1','Du ska förklara detta för en klasskamrat: Ett tal som visar delar av en helhet kallas … Vilket begrepp menas?','bråk',array['decimal','bråk','produkt','kvot'],'En kaka delas i åtta lika stora bitar. Två bitar äts upp. Hur stor del av kakan har ätits?','2/8',array['6/8','2/6','2/8','8/2'],'Två av åtta lika stora bitar är två åttondelar.',true,false),
(5,'matte-g5-mirror-10-p-7','matte-g5-mirror-10-p-7-r259','matte',2,'bb5bf2cf5abe59fa','r259-6185a77482fb7e1c','Vilket ämnesord beskriver följande? Ett tal som visar delar av en helhet kallas …','bråk',array['kvot','decimal','produkt','bråk'],'En chokladkaka delas i fyra lika stora delar. Du får hälften av kakan. Hur många delar får du?','2',array['1','3','4','2'],'Hälften av fyra delar är två delar.',true,false),
(5,'matte-g5-mirror-11-p-1','matte-g5-mirror-11-p-1-r259','matte',2,'1c3ec64cd1b1ac03','r259-7c6fd1b49ecbee84','Du ska förklara detta för en klasskamrat: Att ersätta ett tal med ett närliggande enklare tal kallas … Vilket begrepp menas?','avrundning',array['multiplikation','avrundning','symmetri','division'],'Vilket tiotal ligger närmast 67?','70',array['60','50','70','80'],'67 ligger tre steg från 70 men sju steg från 60.',true,false),
(5,'matte-g5-mirror-15-p-10','matte-g5-mirror-15-p-10-r259','matte',2,'1dd312bd6c41b8db','r259-18593776924ba016','Du ska förklara detta för en klasskamrat: Enheten som ofta används för att mäta en vuxens massa är … Vilket begrepp menas?','kilogram',array['meter','minut','liter','kilogram'],'En matkasse väger 3 kg och en annan 5 kg. Hur mycket väger de tillsammans?','8 kg',array['2 kg','15 kg','8 kg','7 kg'],'Lägg ihop båda massorna: 3 + 5 = 8 kg.',true,false),
(5,'matte-g5-mirror-15-p-6','matte-g5-mirror-15-p-6-r259','matte',3,'e194ed6d0d6d0c4f','r259-3ac9771e28ab0540','Vilket ämnesord beskriver följande? En figur som kan delas i spegelbildslika delar har …','symmetri',array['volym','symmetri','skala','omkrets'],'Vilken bokstav har lodrät spegelsymmetri om den skrivs med raka linjer?','A',array['F','L','R','A'],'En lodrät linje genom mitten av ett symmetriskt skrivet A delar det i två spegelbilder.',true,false),
(5,'matte-g5-mirror-16-p-5','matte-g5-mirror-16-p-5-r259','matte',3,'92f5c5d9251fc194','r259-c39d56f39405065d','Du ska förklara detta för en klasskamrat: En ordnad uppställning av uppgifter i rader och kolumner är en … Vilket begrepp menas?','tabell',array['tabell','bråk','skala','vinkel'],'I en tabell står måndag 5, tisdag 7 och onsdag 4 utlånade böcker. Vilken dag lånades flest böcker?','Tisdag',array['Måndag','Onsdag','Tisdag','Alla lika'],'Jämför talen 5, 7 och 4. Sju är störst.',true,false),
(5,'matte-g5-mirror-16-p-6','matte-g5-mirror-16-p-6-r259','matte',3,'3284b7f33e0d7d1b','r259-6c2dd4ef954724e3','Vilket ämnesord beskriver följande? En ordnad uppställning av uppgifter i rader och kolumner är en …','tabell',array['vinkel','bråk','tabell','skala'],'En tabell visar 8 röda och 6 blå pennor. Hur många fler röda än blå pennor finns?','2',array['14','6','8','2'],'För att hitta skillnaden subtraherar du 6 från 8.',true,false),
(5,'matte-g5-mirror-23-p-2','matte-g5-mirror-23-p-2-r259','matte',4,'37f16134456c1c4f','r259-039c99156ac31617','Du ska förklara detta för en klasskamrat: Omkrets är längden runt en figur. Vilket begrepp menas?','omkrets',array['omkrets','volym','vinkel','area'],'En kvadrat har sidor som är 6 cm långa. Vad är omkretsen?','24 cm',array['12 cm','18 cm','24 cm','36 cm'],'Omkretsen är längden runt figuren: fyra sidor × 6 cm = 24 cm.',true,false),
(5,'matte-g5-mirror-23-p-3','matte-g5-mirror-23-p-3-r259','matte',4,'e1b83827af43b563','r259-35d46738d72931b4','Vilket ämnesord beskriver följande? Omkrets är längden runt en figur.','omkrets',array['area','volym','omkrets','vinkel'],'En rektangel har sidorna 7 m och 3 m. Hur långt är det runt rektangeln?','20 m',array['10 m','21 m','14 m','20 m'],'Lägg ihop alla fyra sidor: 7 + 3 + 7 + 3 = 20 m.',true,false),
(5,'matte-g5-mirror-24-p-3','matte-g5-mirror-24-p-3-r259','matte',4,'632bf8ccdb34d85b','r259-1e4070a155c3124c','Vilket ämnesord beskriver följande? Enheten som passar för mängden mjölk i ett paket är …','liter',array['kilogram','centimeter','liter','grad'],'Vilken mängd är störst?','2 liter',array['15 deciliter','10 deciliter','5 deciliter','2 liter'],'En liter är 10 deciliter. Två liter är därför 20 deciliter.',true,false),
(5,'geografi-13-p5','geografi-13-p5-r259','geografi',1,'df3daf99e62e5c24','df3daf99e62e5c24','Vad visar en tematisk karta?','Ett särskilt tema, till exempel nederbörd eller befolkning',array['Endast nationsflaggor','Alla detaljer samtidigt','Ett särskilt tema, till exempel nederbörd eller befolkning','Bara vägar'],'Vad visar en tematisk karta?','Ett särskilt tema, till exempel nederbörd eller befolkning',array['Hur man hittar den kortaste vägen mellan två valfria adresser.','Hur kartbladet är tillverkat och vilket papper som använts.','Ett särskilt tema, till exempel nederbörd eller befolkning','Hur alla kartor i en kartbok är ordnade efter sidnummer.'],'Tematiska kartor visar geografisk information om ett utvalt ämne.',true,false),
(5,'historia-block-14-d4-r31','historia-block-14-d4-r31-r259','historia',5,'ca1577e557ee1854','ca1577e557ee1854','En kyrkbok visar att en familj flyttade 1887. Vad behöver du mer för att förstå varför?','Källor som berättar om familjens omständigheter',array['Bara samma årtal igen','Källor som berättar om familjens omständigheter','Ett modernt gatunamn','En karta utan datum'],'En kyrkbok visar att en familj flyttade 1887. Vad behöver du mer för att förstå varför?','Källor som berättar om familjens omständigheter',array['En annan kyrkbok som bara återger samma flyttdatum.','Källor som berättar om familjens omständigheter','En karta som enbart visar avståndet mellan de två orterna.','En lista över vilka veckodagar som inföll under året 1887.'],'Flyttdatum berättar när, men inte alltid varför.',true,false),
(5,'religion-6-p6','religion-6-p6-r259','religion',1,'94c13cf1b626c171','94c13cf1b626c171','Vad är en tradition?','Något människor brukar göra och föra vidare',array['En väderkarta','En matematisk regel','Något människor brukar göra och föra vidare','Enbart en lag'],'Vad är en tradition?','Något människor brukar göra och föra vidare',array['Något som händer en enda gång utan att någon vill upprepa det','Något som betyder att alla människor måste ha samma åsikt','Något människor brukar göra och föra vidare','Något som aldrig får förändras när en ny generation tar över'],'Traditioner förs vidare i familjer, grupper och samhällen.',true,false),
(5,'religion-6-p8','religion-6-p8-r259','religion',1,'f9199b060b490baa','f9199b060b490baa','Vad är en helig byggnad?','En plats med särskild religiös betydelse',array['En räkneoperation','En vanlig vägskylt','En plats med särskild religiös betydelse','Ett väderfenomen'],'Vad är en helig byggnad?','En plats med särskild religiös betydelse',array['En plats som automatiskt blir helig för att huset är mycket gammalt','En plats där varje besökare måste tycka precis samma sak','En plats med särskild religiös betydelse','En plats som alltid är helig för att många människor bor där'],'Olika religioner har olika heliga byggnader och platser.',true,false),
(5,'religion-13-p1','religion-13-p1-r259','religion',1,'08ccf574ac7d8ee0','08ccf574ac7d8ee0','Vad är ett etiskt dilemma?','Ett svårt val där viktiga värden står mot varandra',array['Att välja favoritfärg','Ett svårt val där viktiga värden står mot varandra','Att läsa en karta','Att lösa 2 + 2'],'Vad är ett etiskt dilemma?','Ett svårt val där viktiga värden står mot varandra',array['Ett val där båda alternativen har exakt samma konsekvenser för alla.','Ett svårt val där viktiga värden står mot varandra','Ett val där det bara gäller att räkna fram ett numeriskt svar.','Ett val där en regel redan avgör saken utan konflikt mellan värden.'],'Etiska dilemman kräver att man väger värden och konsekvenser.',true,false),
(5,'biologi-14-r34-extra-11','biologi-14-r34-extra-11-r259','biologi',3,'6b44500b2e4bda91','6b44500b2e4bda91','Var sitter människans hjärta i förhållande till lungorna?','I bröstkorgen mellan lungorna, något åt vänster',array['I bröstkorgen mellan lungorna, något åt vänster','Längst upp i huvudet','Under urinblåsan','Bakom knäna'],'Var sitter människans hjärta i förhållande till lungorna?','I bröstkorgen mellan lungorna, något åt vänster',array['I bröstkorgen mellan lungorna, något åt vänster','I bröstkorgen utanför höger lunga nära kroppens högra sida','I bukhålan under diafragman mellan magsäcken och levern','I bröstkorgen inne i den vänstra lungan bakom dess vävnad'],'Hjärtat ligger i bröstkorgen och skyddas bland annat av revbenen.',true,false),
(5,'biologi-15-p10-r34','biologi-15-p10-r34-r259','biologi',3,'326daeb0f45dbbba','326daeb0f45dbbba','Vad betyder det att mat innehåller kostfiber?','Den innehåller ämnen som inte bryts ner helt av våra egna matsmältningsenzymer',array['Den innehåller ämnen som inte bryts ner helt av våra egna matsmältningsenzymer','Den innehåller benvävnad','Den ger automatiskt alla vitaminer','Den består endast av vatten'],'Vad betyder det att mat innehåller kostfiber?','Den innehåller ämnen som inte bryts ner helt av våra egna matsmältningsenzymer',array['Den innehåller ämnen som inte bryts ner helt av våra egna matsmältningsenzymer','Den innehåller ämnen som alltid bryts ned fullständigt till aminosyror i magsäcken.','Den innehåller endast fetter som snabbt tas upp från tunntarmen.','Den innehåller kolhydrater som alltid omvandlas helt till glukos av våra enzymer.'],'Fibrer påverkar bland annat tarmens funktion och kan användas av vissa tarmbakterier.',true,false),
(5,'fysik-13-p6-r35','fysik-13-p6-r35-r259','fysik',5,'8ec984f89dcf3c34','8ec984f89dcf3c34','Varför inträffar solförmörkelse bara ibland vid nymåne?','Månens bana lutar så den oftast passerar över eller under solen sett från jorden',array['Månen blir genomskinlig varje månad','Solen slocknar slumpmässigt','Jorden upphör att rotera','Månens bana lutar så den oftast passerar över eller under solen sett från jorden'],'Varför inträffar solförmörkelse bara ibland vid nymåne?','Månens bana lutar så den oftast passerar över eller under solen sett från jorden',array['Månens bana ligger exakt i samma plan men månen är osynlig när den passerar solen','Månens bana lutar så att jorden alltid hamnar mellan månen och solen vid nymåne','Månens bana är exakt cirkulär och varje nymåne inträffar därför bakom jorden','Månens bana lutar så den oftast passerar över eller under solen sett från jorden'],'Solen, månen och jorden måste ligga tillräckligt nära samma linje.',true,false),
(5,'fysik-25-r35-extra-11','fysik-25-r35-extra-11-r259','fysik',5,'c44999e2c34931f8','c44999e2c34931f8','Två väderprognoser för samma dag skiljer sig. Hur bör du bedöma dem?','Jämför tidpunkt, osäkerhet och vilka modeller eller observationer de bygger på',array['Jämför tidpunkt, osäkerhet och vilka modeller eller observationer de bygger på','Radera alla mätdata','Anta att båda är exakta','Välj alltid den som visar mest sol'],'Två väderprognoser för samma dag skiljer sig. Hur bör du bedöma dem?','Jämför tidpunkt, osäkerhet och vilka modeller eller observationer de bygger på',array['Jämför tidpunkt, osäkerhet och vilka modeller eller observationer de bygger på','Välj den som har flest decimaler och anta att den därför alltid har minst osäkerhet','Jämför endast prognosernas färger och utgå från att den ljusaste alltid stämmer','Gör ett medelvärde av prognoserna och anta att det måste bli exakt rätt värde'],'Väderprognoser bygger på modeller som kan ge olika resultat och uppdateras.',true,false),
(5,'kemi-8-p1-r36','kemi-8-p1-r36-r259','kemi',2,'8187889722301c85','8187889722301c85','Vad är en legering, till exempel brons?','Ett metalliskt material av minst två grundämnen',array['Ett lager av papper','En typ av rent vatten','En ren gas','Ett metalliskt material av minst två grundämnen'],'Vad är en legering, till exempel brons?','Ett metalliskt material av minst två grundämnen',array['Ett rent grundämne som alltid består av bara en sorts atomer.','Ett material där metallbitar ligger bredvid varandra utan att bilda ett gemensamt material.','Ett ämne som måste bestå av exakt två ickemetaller.','Ett metalliskt material av minst två grundämnen'],'En legering är ett metalliskt material som innehåller minst två grundämnen, varav minst ett är en metall. Brons består vanligtvis huvudsakligen av koppar och tenn.',true,false),
(5,'kemi-8-p5-r36','kemi-8-p5-r36-r259','kemi',2,'3479846793af269f','3479846793af269f','Vad tillverkas många vanliga plaster huvudsakligen av?','Råvaror baserade på olja eller naturgas, ibland biomassa',array['Råvaror baserade på olja eller naturgas, ibland biomassa','Enbart järnmalm','Enbart vanligt vatten','Enbart bordssalt'],'Vad tillverkas många vanliga plaster huvudsakligen av?','Råvaror baserade på olja eller naturgas, ibland biomassa',array['Råvaror baserade på olja eller naturgas, ibland biomassa','Råvaror baserade på malm som enbart innehåller metallen järn','Råvaror bestående av rent bordssalt utan andra ingredienser','Råvaror bestående av rent vatten utan kolhaltiga ämnen'],'Många plastmaterial tillverkas från kolbaserade råvaror.',true,false),
(6,'matte-18-p10','matte-18-p10-r259','matte',4,'e499a7cfa4fab26e','r259-fa309d77ce47d6a0','Vilket ämnesord beskriver följande? Ett tal mindre än noll kallas …','negativt tal',array['bråkform','negativt tal','positivt tal','primtal'],'Vilket tal ligger mellan −9 och −5 på tallinjen?','−7',array['−7','−10','−4','7'],'−7 är större än −9 men mindre än −5.',true,false),
(6,'matte-19-p10','matte-19-p10-r259','matte',4,'2e4e3789ed7a997d','r259-48f3997996891840','Vilket ämnesord beskriver följande? En bokstav som står för ett okänt eller varierande tal är en …','variabel',array['koefficient','vinkel','variabel','kvot'],'En biobiljett kostar 95 kr. Vilket uttryck anger priset för x biljetter?','95x',array['95x','95 + x','95 ÷ x','x − 95'],'Antalet biljetter multipliceras med styckpriset.',true,false),
(6,'matte-19-p9','matte-19-p9-r259','matte',4,'161fed441131aaee','r259-4bf3e360b8879426','Du ska förklara detta för en klasskamrat: En bokstav som står för ett okänt eller varierande tal är en … Vilket begrepp menas?','variabel',array['vinkel','kvot','koefficient','variabel'],'Uttrycket 4n + 3 beskriver antalet pärlor i ett mönster. Hur många pärlor finns om n = 5?','23',array['15','20','35','23'],'Byt n mot 5: 4 × 5 + 3 = 23.',true,false),
(6,'matte-block-19-d4','matte-block-19-d4-r259','matte',4,'2d3e7d46f5189e9d','r259-9139f3b5300ce815','Du ska förklara detta för en klasskamrat: Ett heltal större än 1 som bara är delbart med 1 och sig självt är ett … Vilket begrepp menas?','primtal',array['sammansatt tal','decimaltal','primtal','kvadrattal'],'Vilket tal har exakt två positiva delare, 1 och talet självt?','29',array['21','27','33','29'],'29 är inte delbart med 2, 3 eller 5 och har inga andra positiva delare än 1 och 29.',true,false),
(6,'matte-31-p4','matte-31-p4-r259','matte',5,'e887da201a9917a2','r259-ef86a57fa9f864ee','Du ska förklara detta för en klasskamrat: Skillnaden mellan 20 % och 25 % är 5 … Vilket begrepp menas?','procentenheter',array['procent','procentenheter','decimaler','tiondelar'],'Andelen som cyklar till skolan ökar från 30 % till 42 %. Hur många procentenheter ökar andelen?','12 procentenheter',array['40 procentenheter','72 procentenheter','28 procentenheter','12 procentenheter'],'Skillnaden är 42 − 30 = 12 procentenheter. Relativ ökning är en annan beräkning.',true,false),
(6,'matte-31-p5','matte-31-p5-r259','matte',5,'025b5aaf14a289f3','r259-a371f3b6ef3dee73','Vilket ämnesord beskriver följande? Skillnaden mellan 20 % och 25 % är 5 …','procentenheter',array['tiondelar','procent','decimaler','procentenheter'],'En andel sjunker från 50 % till 40 %. Hur stor är minskningen i procentenheter?','10 procentenheter',array['10 procentenheter','20 procentenheter','40 procentenheter','90 procentenheter'],'Skillnaden är 50 − 40 = 10 procentenheter. Relativt ursprunget är minskningen däremot 20 %.',true,false),
(6,'matte-45-p3','matte-45-p3-r259','matte',5,'7f6b301b2bd800a8','r259-342b5082f85feb40','Vilket ämnesord beskriver följande? Hur stor chans det är att något inträffar beskrivs med …','sannolikhet',array['proportionalitet','omkrets','sannolikhet','area'],'Du kastar en vanlig sexsidig tärning två gånger. Vad är sannolikheten att båda gångerna få en sexa?','1/36',array['1/36','1/6','1/12','1/3'],'Kasten är oberoende. Multiplicera 1/6 med 1/6 så får du 1/36.',true,false),
(6,'svenska-15-p4-r28','svenska-15-p4-r28-r259','svenska',1,'c8795a59e90c7b3b','c8795a59e90c7b3b','Du vill övertyga skolan om att införa en läshörna. Vilket argument ger bäst stöd åt förslaget?','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.',array['Hörnan kan ligga var som helst.','Många stolar är blå.','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.','Vissa böcker har långa titlar.'],'Du vill övertyga skolan om att införa en läshörna. Vilket argument ger bäst stöd åt förslaget?','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.',array['En läshörna kan få samma färg som skolans andra möbler.','En läshörna kan ha ett namn som liknar skolans andra rum.','En lugn plats kan hjälpa fler elever att koncentrera sig på läsningen.','En läshörna kan ligga där en tidigare hylla har stått.'],'Ett argument förklarar varför förslaget är bra. Här kopplas läshörnan till bättre koncentration, vilket kan hjälpa elever att läsa.',true,false),
(6,'svenska-15-p7-r28','svenska-15-p7-r28-r259','svenska',2,'ef51f9a0d3c3127e','ef51f9a0d3c3127e','Vilken mening skiljer tydligast ett argument från själva förslaget?','Skolan bör ha fler vattenstationer eftersom elever behöver kunna dricka under dagen.',array['Det finns vatten och skola.','Skolan bör ha fler vattenstationer eftersom elever behöver kunna dricka under dagen.','Vatten är vatten.','En vattenstation står i en korridor.'],'Vilken mening skiljer tydligast ett argument från själva förslaget?','Skolan bör ha fler vattenstationer eftersom elever behöver kunna dricka under dagen.',array['Skolan bör ha fler vattenstationer och även måla om korridorerna.','Skolan bör ha fler vattenstationer eftersom elever behöver kunna dricka under dagen.','Skolan bör ha fler vattenstationer på två av skolans våningar.','Skolan bör ha fler vattenstationer, helst med blå och gröna detaljer.'],'Första delen är förslaget; eftersom introducerar ett skäl.',true,false),
(6,'svenska-16-p4','svenska-16-p4-r259','svenska',4,'f5cc84a8a6da4275','f5cc84a8a6da4275','Vad är syftet med att ange källor i en faktatext?','Att visa var uppgifterna kommer ifrån så de kan kontrolleras',array['Att göra texten längre','Att visa var uppgifterna kommer ifrån så de kan kontrolleras','Att dölja författaren','Att göra åsikter till fakta'],'Vad är syftet med att ange källor i en faktatext?','Att visa var uppgifterna kommer ifrån så de kan kontrolleras',array['Att visa vilka ord som är svåra så de kan förklaras','Att visa var uppgifterna kommer ifrån så de kan kontrolleras','Att visa vilken del av texten som är tänkt som inledning','Att visa vilken personlig åsikt författaren vill övertyga om'],'Källhänvisningar gör uppgifter möjliga att kontrollera.',true,false),
(6,'svenska-30-p10','svenska-30-p10-r259','svenska',5,'969aae7f4b336a0a','969aae7f4b336a0a','En elev säger: ”Alla tycker att vi ska byta matsedel.” Vilken följdfråga hjälper gruppen att granska argumentet?','Hur vet vi att alla håller med, och har vi frågat olika elever?',array['Hur vet vi att alla håller med, och har vi frågat olika elever?','Vad har du för skostorlek?','Var köpte du din penna?','Vilken färg har tavlan?'],'En elev säger: ”Alla tycker att vi ska byta matsedel.” Vilken följdfråga hjälper gruppen att granska argumentet?','Hur vet vi att alla håller med, och har vi frågat olika elever?',array['Hur vet vi att alla håller med, och har vi frågat olika elever?','Hur länge har vi haft den nuvarande matsedeln och när ändrades den?','Vilka maträtter skulle vi vilja lägga till på den nya matsedeln?','Hur skulle vi kunna presentera vårt förslag för skolans kök?'],'Följdfrågan undersöker om påståendet verkligen har stöd i vad eleverna tycker.',true,false),
(6,'geografi-6-p2','geografi-6-p2-r259','geografi',1,'cdebc93d8d2b78e3','cdebc93d8d2b78e3','Varför kan översvämningar få större följder i vissa områden?','Bebyggelse och bristande skydd kan göra fler människor och byggnader utsatta',array['Bebyggelse och bristande skydd kan göra fler människor och byggnader utsatta','Alla områden har samma risk','Vatten påverkar aldrig vägar','Översvämningar sker bara i öknar'],'Varför kan översvämningar få större följder i vissa områden?','Bebyggelse och bristande skydd kan göra fler människor och byggnader utsatta',array['Bebyggelse och bristande skydd kan göra fler människor och byggnader utsatta','Lika högt vatten ger alltid lika stora skador oavsett hur området används','Områden med färre invånare får alltid störst skador oavsett skydd','Endast mängden regn avgör följderna, inte var hus och vägar ligger'],'Risk beror både på faran och hur utsatta och förberedda människor är.',true,false),
(6,'historia-16-p1','historia-16-p1-r259','historia',2,'65cfba4c1745042c','65cfba4c1745042c','Vad var reformationen i Europa på 1500-talet?','En religiös rörelse som ledde till stora förändringar inom kristendomen',array['En religiös rörelse som ledde till stora förändringar inom kristendomen','En uppfinning av ångmaskinen','En period utan några kyrkor','En ny typ av jordbruk'],'Vad var reformationen i Europa på 1500-talet?','En religiös rörelse som ledde till stora förändringar inom kristendomen',array['En religiös rörelse som ledde till stora förändringar inom kristendomen','En politisk rörelse som införde allmän rösträtt i Europas stater.','En vetenskaplig rörelse som organiserade universitetens forskning i kemi.','En ekonomisk rörelse som industrialiserade Europas verkstäder på 1500-talet.'],'Reformationen förändrade kyrkan och ledde till att protestantiska kyrkor växte fram.',true,false),
(6,'historia-18-p7','historia-18-p7-r259','historia',3,'8cfc7ba66146264f','8cfc7ba66146264f','Varför spelar tidssamband roll när man bedömer en källa?','En källa nära händelsen kan ha direkt information, men kan ändå vara vinklad',array['En källa nära händelsen kan ha direkt information, men kan ändå vara vinklad','En ny källa är alltid sann','En gammal källa är alltid värdelös','Datum behöver aldrig kontrolleras'],'Varför spelar tidssamband roll när man bedömer en källa?','En källa nära händelsen kan ha direkt information, men kan ändå vara vinklad',array['En källa nära händelsen kan ha direkt information, men kan ändå vara vinklad','En källa som skrevs först är alltid neutral och behöver inte granskas.','En källa som skrevs långt senare måste alltid ha bättre tillgång till förstahandsuppgifter.','En källa som ligger nära händelsen i tid kan aldrig vara beroende av andra personer.'],'Närhet i tid kan vara viktig, men gör inte en källa automatiskt tillförlitlig.',true,false),
(6,'historia-19-p6','historia-19-p6-r259','historia',3,'f882a117de9f3ad3','f882a117de9f3ad3','Vad innebär att en källa är beroende av en annan källa?','Den återger information från den andra i stället för att vara ett oberoende belägg',array['Den återger information från den andra i stället för att vara ett oberoende belägg','Den är alltid äldre','Den är automatiskt mer trovärdig','Den saknar alltid datum'],'Vad innebär att en källa är beroende av en annan källa?','Den återger information från den andra i stället för att vara ett oberoende belägg',array['Den återger information från den andra i stället för att vara ett oberoende belägg','Den handlar om samma händelse men bygger på en självständig observation.','Den är skriven under samma år men av en person som inte kände den andra källan.','Den beskriver samma plats men en helt annan händelse än den andra källan.'],'Om flera texter bygger på samma ursprungskälla är de inte flera oberoende bekräftelser.',true,false),
(6,'historia-block-16-d3-r31','historia-block-16-d3-r31-r259','historia',4,'1ee5c53685c294b3','1ee5c53685c294b3','Vad innebar indelningsverket i det äldre Sverige?','En organisation för att ordna bland annat soldaters försörjning genom gårdar och torp',array['Ett system för att mäta stjärnor','Ett sätt att välja allmän riksdag','En järnvägsreform','En organisation för att ordna bland annat soldaters försörjning genom gårdar och torp'],'Vad innebar indelningsverket i det äldre Sverige?','En organisation för att ordna bland annat soldaters försörjning genom gårdar och torp',array['En organisation där städer valde kungens efterträdare genom allmänna val','En organisation för att bygga järnvägar med arbetskraft från gårdar och torp','En organisation där socknar tog ut avgifter för att driva handelshamnar','En organisation för att ordna bland annat soldaters försörjning genom gårdar och torp'],'Indelningsverket knöt delar av militärens försörjning till samhällets resurser.',true,false),
(6,'historia-27-p7-v31','historia-27-p7-v31-r259','historia',5,'9918fa2cd1f7e2da','9918fa2cd1f7e2da','Hur kunde 1800-talets industrialisering påverka kvinnors arbete?','Vissa fick nya lönearbeten samtidigt som många fortsatte med obetalt arbete i hemmet',array['Vissa fick nya lönearbeten samtidigt som många fortsatte med obetalt arbete i hemmet','Alla kvinnor gjorde exakt samma arbete','Hemarbete upphörde genast','Löneskillnader försvann automatiskt'],'Hur kunde 1800-talets industrialisering påverka kvinnors arbete?','Vissa fick nya lönearbeten samtidigt som många fortsatte med obetalt arbete i hemmet',array['Vissa fick nya lönearbeten samtidigt som många fortsatte med obetalt arbete i hemmet','Fabriksarbete ersatte omedelbart alla kvinnors omsorgsarbete och hushållssysslor','Alla kvinnor utestängdes från lönearbete när de nya fabrikerna började byggas','Kvinnors och mäns löner blev omedelbart lika inom alla industrins yrken'],'Nya arbeten förändrade möjligheter men gamla arbetsmönster bestod ofta.',true,false),
(6,'religion-11-p1','religion-11-p1-r259','religion',1,'b78d5d43b2979aac','b78d5d43b2979aac','Vad menas med en livsåskådning?','Tankar om livet, människan och vad som är viktigt',array['Tankar om livet, människan och vad som är viktigt','En matematisk formel','Ett väderstreck','En sorts karta'],'Vad menas med en livsåskådning?','Tankar om livet, människan och vad som är viktigt',array['Tankar om livet, människan och vad som är viktigt','Tankar om hur ett lands vägnät kan planeras för att minska trängsel','Regler för hur datum ska skrivas likadant i alla officiella dokument','Uppgifter om en persons födelseort utan tankar om livet eller värden'],'Livsåskådningar kan vara religiösa eller icke-religiösa.',true,false),
(6,'religion-9-p1','religion-9-p1-r259','religion',2,'08ccf574ac7d8ee0','08ccf574ac7d8ee0','Vad är ett etiskt dilemma?','Två viktiga värden står mot varandra i ett svårt val',array['Att välja favoritfärg','Att läsa en väderkarta','Att lösa 2 + 2','Två viktiga värden står mot varandra i ett svårt val'],'Vad är ett etiskt dilemma?','Två viktiga värden står mot varandra i ett svårt val',array['Två enkla sätt att välja samma rättvisa lösning utan konflikt','Två påståenden där det ena kan motbevisas med en enkel mätning','Två likvärdiga färger där inget val påverkar något viktigt värde','Två viktiga värden står mot varandra i ett svårt val'],'Etiska dilemman kräver att man väger värden och konsekvenser.',true,false),
(6,'religion-10-p2','religion-10-p2-r259','religion',3,'fe741c80dd1b7df4','fe741c80dd1b7df4','En klasskamrat beskriver sin tro på ett sätt du inte känner igen. Vad är bäst?','Lyssna respektfullt och komma ihåg att människor inom samma religion kan tänka olika',array['Lyssna respektfullt och komma ihåg att människor inom samma religion kan tänka olika','Säga att personen har fel direkt','Anta att alla andra tror likadant','Göra narr av personen'],'En klasskamrat beskriver sin tro på ett sätt du inte känner igen. Vad är bäst?','Lyssna respektfullt och komma ihåg att människor inom samma religion kan tänka olika',array['Lyssna respektfullt och komma ihåg att människor inom samma religion kan tänka olika','Utgå från att klasskamraten måste ha missförstått sin egen tro.','Avbryt och förklara att alla som tillhör religionen måste tycka likadant.','Undvik att lyssna eftersom bara det du tidigare lärt dig kan vara korrekt.'],'Det finns ofta stor variation i hur människor tolkar och praktiserar religion.',true,false),
(6,'religion-21-p10-r32','religion-21-p10-r32-r259','religion',5,'d377480714dce398','d377480714dce398','Vad visar att hinduism och buddhism har både gemensamma och olika tankar?','Båda har kretsloppsföreställningar men olika syn på exempelvis jaget och befrielse',array['Båda har kretsloppsföreställningar men olika syn på exempelvis jaget och befrielse','De har helt samma lära','De saknar alla historiska samband','De delar exakt samma heliga skrifter'],'Vad visar att hinduism och buddhism har både gemensamma och olika tankar?','Båda har kretsloppsföreställningar men olika syn på exempelvis jaget och befrielse',array['Båda har kretsloppsföreställningar men olika syn på exempelvis jaget och befrielse','Båda lär att en oföränderlig själ har exakt samma roll i varje religiös riktning','Båda har samma syn på befrielse och föreskriver alltid identiska religiösa handlingar','Båda saknar föreställningar om återfödelse och betonar endast ett enda jordeliv'],'Religionerna har historiska samband men skiljer sig i centrala föreställningar.',true,false),
(6,'bio6-v23-b6-q6','bio6-v23-b6-q6-r259','biologi',4,'d72d709095b01c93','d72d709095b01c93','Vad är antibiotikaresistens?','När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade',array['När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade','När virus blir till svampar','När alla bakterier slutar dela sig','När kroppen blir resistent mot vatten'],'Vad är antibiotikaresistens?','När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade',array['När bakterier kan överleva eller växa trots ett antibiotikum som tidigare fungerade','När en människas kropp vänjer sig vid antibiotika så att alla bakterier blir okänsliga.','När en bakterie förökar sig snabbt utan att dess känslighet för antibiotika ändras.','När ett antibiotikum förstörs i en förpackning innan det används.'],'Antibiotika kan döda eller hämma känsliga bakterier. Resistenta bakterier påverkas mindre och kan överleva och föröka sig. Det är bakterierna, inte människan, som är resistenta.',true,false),
(6,'kemi-16-p3-r36','kemi-16-p3-r36-r259','kemi',1,'100144f5327bae07','100144f5327bae07','Vilken är reaktionsprodukten när järn reagerar med syre och vatten vid rostning?','Rost, en blandning av järnets oxider och närstående föreningar',array['Rent vatten enbart','Rost, en blandning av järnets oxider och närstående föreningar','Bordssalt','Rent aluminium'],'Vilken är reaktionsprodukten när järn reagerar med syre och vatten vid rostning?','Rost, en blandning av järnets oxider och närstående föreningar',array['En blandning av kopparoxider och deras närstående föreningar','Rost, en blandning av järnets oxider och närstående föreningar','Rent metalliskt järn utan några syre- eller vattenhaltiga föreningar','En blandning av aluminiumoxider och deras närstående föreningar'],'Rost består huvudsakligen av järnföreningar som bildas genom korrosion.',true,false),
(6,'kemi-16-p6-r36','kemi-16-p6-r36-r259','kemi',3,'0ad3f8c9d21a6026','0ad3f8c9d21a6026','Hur kan massans bevarande undersökas i en säker lärarledd jämförelse?','Jämför den sammanlagda massan före och efter och räkna med alla ämnen som lämnar eller tillförs',array['Väg bara den synliga resten','Väg enbart den ena reaktanten','Jämför den sammanlagda massan före och efter och räkna med alla ämnen som lämnar eller tillförs','Jämför färgen i stället för massan'],'Hur kan massans bevarande undersökas i en säker lärarledd jämförelse?','Jämför den sammanlagda massan före och efter och räkna med alla ämnen som lämnar eller tillförs',array['Jämför massan före och efter men bortse från alla ämnen som lämnar försöksbehållaren','Jämför endast den största fasta bitens massa och utelämna andra ämnen i jämförelsen','Jämför den sammanlagda massan före och efter och räkna med alla ämnen som lämnar eller tillförs','Jämför endast volymen före och efter och anta att lika volym alltid betyder lika massa'],'För att pröva bevarandet måste all materia räknas med.',true,false),
(6,'kemi-19-p5-r36','kemi-19-p5-r36-r259','kemi',4,'2e85ab2e9b5dfb3b','2e85ab2e9b5dfb3b','Varför är växande träd en del av kolets kretslopp?','De kan ta upp koldioxid genom fotosyntesen och lagra kol i biomassa',array['De tar bort jordens alla gaser','De kan ta upp koldioxid genom fotosyntesen och lagra kol i biomassa','De kan inte innehålla kol','De består enbart av vattenånga'],'Varför är växande träd en del av kolets kretslopp?','De kan ta upp koldioxid genom fotosyntesen och lagra kol i biomassa',array['De kan ta upp kvävgas genom fotosyntesen och omvandla den till kol.','De kan ta upp koldioxid genom fotosyntesen och lagra kol i biomassa','De kan omvandla syre från luften direkt till nya kolatomer i veden.','De kan ta upp vatten ur jorden och låta allt kol försvinna ur kretsloppet.'],'Fotosyntes bygger kolhaltiga ämnen från bland annat koldioxid.',true,false),
(6,'kemi-20-r36-extra-11','kemi-20-r36-extra-11-r259','kemi',5,'d666ce1f58d085b9','d666ce1f58d085b9','Vad kan hända med jästens näringsämnen när jäst arbetar i en deg?','Socker kan omvandlas och bilda bland annat koldioxid som får degen att jäsa',array['Alla partiklar slutar röra sig','Socker kan omvandlas och bilda bland annat koldioxid som får degen att jäsa','Jästen gör degen till ren metall','Allt mjöl försvinner'],'Vad kan hända med jästens näringsämnen när jäst arbetar i en deg?','Socker kan omvandlas och bilda bland annat koldioxid som får degen att jäsa',array['Socker kan enbart lösas upp utan att jästens ämnesomsättning bildar några nya ämnen','Socker kan omvandlas och bilda bland annat koldioxid som får degen att jäsa','Socker kan omvandlas till rent syre som förbrukas direkt när degen expanderar','Socker kan enbart omvandlas till orörliga fasta partiklar utan att någon gas bildas'],'Jäst kan jäsa socker och bilda koldioxid som ger gasbubblor i degen.',true,false),
(6,'samhallskunskap-21-p4-r33','samhallskunskap-21-p4-r33-r259','samhallskunskap',2,'0f38d583479489d3','0f38d583479489d3','Hur skiljer sig ett politiskt vallöfte från ett fattat beslut?','Ett löfte beskriver föreslagen politik, ett beslut har antagits enligt beslutsgången',array['Ett beslut saknar alltid konsekvenser','Ett vallöfte är alltid en ny lag','Ett löfte beskriver föreslagen politik, ett beslut har antagits enligt beslutsgången','Ett löfte kan aldrig ändras'],'Hur skiljer sig ett politiskt vallöfte från ett fattat beslut?','Ett löfte beskriver föreslagen politik, ett beslut har antagits enligt beslutsgången',array['Ett löfte har redan blivit en bindande lag, medan ett beslut fortfarande bara är ett förslag.','Ett löfte antas alltid i riksdagen, medan ett beslut bara får fattas under en valkampanj.','Ett löfte beskriver föreslagen politik, ett beslut har antagits enligt beslutsgången','Ett löfte och ett beslut innebär båda att förslaget genast är genomfört i praktiken.'],'Politiska förslag måste behandlas innan de blir beslut.',true,false),
(20,'adult-historia-04-q01-a47','adult-historia-04-q01-a47-r259','historia',2,'937f3039d3f1557b','937f3039d3f1557b','Vilket dokument antogs 1789 under franska revolutionen och formulerade medborgerliga rättigheter?','Förklaringen om människans och medborgarens rättigheter',array['Förklaringen om människans och medborgarens rättigheter','Wienkongressens slutakt','Magna Carta','Versaillesfördraget'],'Vilket dokument antogs 1789 under franska revolutionen och formulerade medborgerliga rättigheter?','Förklaringen om människans och medborgarens rättigheter',array['Förklaringen om människans och medborgarens rättigheter','Förklaringen om kvinnans och medborgarinnans rättigheter','Deklarationen om den amerikanska självständigheten','Förenta staternas tillägg om medborgerliga rättigheter'],'Dokumentet uttryckte bland annat frihet och rättslig jämlikhet.',true,true),
(20,'adult-kemi-04-q01','adult-kemi-04-q01-r259','kemi',2,'dd052b819283c396','dd052b819283c396','Vad betecknar pH ungefär i en utspädd vattenlösning?','Negativa tiologaritmen av vätejonaktiviteten',array['Protonmottagare','Negativa tiologaritmen av vätejonaktiviteten','Amfolyt','pH sjunker en enhet'],'Vad betecknar pH ungefär i en utspädd vattenlösning?','Negativa tiologaritmen av vätejonaktiviteten',array['Negativa tiologaritmen av hydroxidjonaktiviteten','Negativa tiologaritmen av vätejonaktiviteten','Tiologaritmen av förhållandet mellan vätejonaktivitet och hydroxidjonaktivitet','Negativa naturliga logaritmen av vätejonaktiviteten'],'pH definieras som minus tiologaritmen av vätejonaktiviteten. En sänkning med en pH-enhet innebär tio gånger högre vätejonaktivitet.',true,true),
(20,'adult-biologi-02-q02','adult-biologi-02-q02-r259','biologi',1,'7a331d7ae416b43f','7a331d7ae416b43f','Vad är genotyp?','En individs genetiska sammansättning vid ett eller flera loci',array['En individs genetiska sammansättning vid ett eller flera loci','Mutation','RNA bildas med DNA som mall','Heterozygot'],'Vad är genotyp?','En individs genetiska sammansättning vid ett eller flera loci',array['En individs genetiska sammansättning vid ett eller flera loci','En individs observerbara egenskaper till följd av gener och miljö','En populations fördelning av allelfrekvenser över flera generationer','En förändring i DNA-sekvensen vid ett eller flera loci'],'Genotypen beskriver den genetiska sammansättningen, till exempel vilka alleler som finns vid ett visst locus. Fenotypen är observerbara egenskaper som kan påverkas av både genotyp och miljö.',true,true),
(20,'adult-biologi-06-q01','adult-biologi-06-q01-r259','biologi',3,'8961ed5c2a00a85a','8961ed5c2a00a85a','Vad skiljer bakterier från typiska eukaryota celler?','Bakterier saknar membranomsluten cellkärna',array['Bakterier saknar membranomsluten cellkärna','Kapsel','Svampar','En värdcell'],'Vad skiljer bakterier från typiska eukaryota celler?','Bakterier saknar membranomsluten cellkärna',array['Bakterier saknar membranomsluten cellkärna','Bakterier saknar alltid ribosomer för att tillverka protein','Bakterier har alltid arvsmassa innesluten i mitokondrier','Bakterier har alltid flera membranomslutna cellkärnor'],'Deras DNA finns i cytoplasmans nukleoid.',true,true),
(20,'adult-biologi-07-q11','adult-biologi-07-q11-r259','biologi',3,'d29413e71a9249fa','d29413e71a9249fa','Varför är fosfolipider amfifila?','De har både hydrofil och hydrofob del',array['Klyvöppningar','Glykolys','De har både hydrofil och hydrofob del','ATP'],'Varför är fosfolipider amfifila?','De har både hydrofil och hydrofob del',array['De har två vattenlösliga delar och saknar opolära kedjor','De är helt opolära och saknar laddningsbara eller polära grupper','De har både hydrofil och hydrofob del','De består enbart av hydrofila sockergrupper utan lipidkedjor'],'Det möjliggör spontana membranstrukturer.',true,true),
(20,'adult-biologi-08-q05','adult-biologi-08-q05-r259','biologi',3,'525914af2cb9afda','525914af2cb9afda','Vad är en confounder?','En bakomliggande faktor som kan förvränga sambandet',array['Hypotes','Placebogrupp','Gelelektrofores','En bakomliggande faktor som kan förvränga sambandet'],'Vad är en confounder?','En bakomliggande faktor som kan förvränga sambandet',array['En mellanliggande faktor som ligger i orsakskedjan från exponering till utfall','En effektmodifierare som ändrar sambandet mellan exponering och utfall','Ett slumpmässigt mätfel som uppstår oberoende av både exponering och utfall','En bakomliggande faktor som kan förvränga sambandet'],'Den kan vara kopplad till både exponering och utfall.',true,true),
(20,'adult-samhallskunskap-05-q01-a47','adult-samhallskunskap-05-q01-a47-r259','samhallskunskap',3,'ffdb6a9723d50955','ffdb6a9723d50955','Vilken skillnad finns mellan Europeiska rådet och Europeiska unionens råd?','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar',array['Det senare är en europeisk domstol','Det förra beslutar om FN:s budget','Båda består av exakt samma personer','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar'],'Vilken skillnad finns mellan Europeiska rådet och Europeiska unionens råd?','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar',array['Det förra samlar medlemsstaternas ministrar, det senare stats- och regeringscheferna','Det förra består av EU-domstolens domare, det senare av Europaparlamentets ledamöter','Det förra samlar EU-kommissionens ledamöter, det senare medlemsstaternas centralbankschefer','Det förra samlar stats- och regeringschefer, det senare medlemsstaternas ministrar'],'Europeiska rådet består bland annat av medlemsländernas stats- och regeringschefer och anger EU:s övergripande politiska riktning. Europeiska unionens råd samlar medlemsländernas ministrar och deltar bland annat i lagstiftningen.',true,true),
(20,'adult-allmanbildning-12-q08','adult-allmanbildning-12-q08-r259','allmanbildning',3,'ed285b9fba8521db','ed285b9fba8521db','Vad är ett skjutmått främst avsett för?','Mätning av bland annat yttre, inre och djupmått',array['Beläggning med zink','Fräsning','Svarvning','Mätning av bland annat yttre, inre och djupmått'],'Vad är ett skjutmått främst avsett för?','Mätning av bland annat yttre, inre och djupmått',array['Mätning av ytjämnhet och mikroskopiska repor på material','Mätning av vinkelavvikelser och vinkellägen hos plana ytor','Mätning av vridmoment och rotationskraft hos skruvförband','Mätning av bland annat yttre, inre och djupmått'],'Skjutmåttet har yttre och inre mätkäftar samt ofta en djupmätare. Det används för att mäta exempelvis diameter, bredd och håldjup.',true,true);

do $guard$
begin
 if exists(select from quality_game_edits_259 e left join aa_league.millionaire_catalog m on m.id=e.old_id
  left join aa_league.duel_catalog d on d.source_id=e.old_id where e.adult and
  (m.id is null or d.id is null or (m.subject,m.tier,m.answer,m.options) is distinct from (e.subject,e.tier,e.old_answer,e.old_options)
  or (d.subject,d.tier,d.family_key,d.prompt,d.answer,d.options) is distinct from (e.subject,e.tier,e.old_group,e.old_prompt,e.old_answer,e.old_options)))
 then raise exception 'Historical adult game catalog mismatch';end if;
 if exists(select from quality_game_edits_259 e left join aa_private.fm_catalog f on f.grade=e.grade and f.id='fm-'||e.old_id where e.family and
  (f.id is null or (f.subject,f.tier,f.family_key,f.prompt,f.answer,f.options) is distinct from (e.subject,e.tier,e.old_group,e.old_prompt,e.old_answer,e.old_options)))
 then raise exception 'Historical family catalog mismatch';end if;
end $guard$;
insert into aa_league.millionaire_catalog(id,subject,tier,answer,options)
select new_id,subject,tier,new_answer,new_options from quality_game_edits_259 where adult;
insert into aa_league.duel_catalog(id,source_id,subject,tier,family_key,prompt,options,answer,explanation)
select 'duel-'||new_id,new_id,subject,tier,new_group,new_prompt,new_options,new_answer,explanation from quality_game_edits_259 where adult;
insert into aa_private.fm_catalog(grade,id,subject,tier,family_key,prompt,options,answer,explanation)
select grade,'fm-'||new_id,subject,tier,new_group,new_prompt,new_options,new_answer,explanation from quality_game_edits_259 where family;
update aa_league.duel_catalog d set active=false from quality_game_edits_259 e where e.adult and d.source_id=e.old_id and d.active;
update aa_private.fm_catalog f set active=false from quality_game_edits_259 e where e.family and f.grade=e.grade and f.id='fm-'||e.old_id and f.active;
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
 where c.active and c.tier=wanted_tier and (wanted_subject is null or c.subject=wanted_subject)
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
   left join prior p on p.subject=x.subject and p.family_key=x.family_key where x.active and x.grade=who.grade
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

-- Draft: apply after 2.59 adult and game catalog revision in the same transaction.
create table aa_private.fm_concept_alias_259(
 grade smallint not null,subject text not null,raw_key text not null,concept_key text not null,
 primary key(grade,subject,raw_key));
alter table aa_private.fm_concept_alias_259 enable row level security;
revoke all on aa_private.fm_concept_alias_259 from public,anon,authenticated;
insert into aa_private.fm_concept_alias_259 values
(3,'matte','02d7b97cbc5fcd7e','00da7152d8261335'),
(3,'matte','0884c7c54755b90c','00da7152d8261335'),
(3,'matte','1cda5863408a4c3d','1c3ec64cd1b1ac03'),
(3,'matte','203d601b7e0cf7a3','00da7152d8261335'),
(3,'matte','214ebda0a83d76af','1c3ec64cd1b1ac03'),
(3,'matte','2e46c2ffe59dbe15','1e9ee9f60b4983d5'),
(3,'matte','3284b7f33e0d7d1b','04d05160d39e36a2'),
(3,'matte','3d9c91498b75c9da','04d05160d39e36a2'),
(3,'matte','3db1ae69aba6152e','2c3b59ada54bda34'),
(3,'matte','407d9cb6646a3064','00da7152d8261335'),
(3,'matte','40b9300cc16cbe5f','1dd312bd6c41b8db'),
(3,'matte','4e70ec22fb19a6c7','1e9ee9f60b4983d5'),
(3,'matte','5bef921ff4134f31','04d05160d39e36a2'),
(3,'matte','5fdbe314aa9cb6ce','1dd312bd6c41b8db'),
(3,'matte','60f17169080b5db3','168f43895d092359'),
(3,'matte','632bf8ccdb34d85b','2c3b59ada54bda34'),
(3,'matte','72017ce31638b7df','168f43895d092359'),
(3,'matte','7c48f8be1dda2162','2c3b59ada54bda34'),
(3,'matte','84a9e4b27382c2f7','37f16134456c1c4f'),
(3,'matte','87b6ea7c9c25bba7','37f16134456c1c4f'),
(3,'matte','8934ad4b69ca8bab','1c3ec64cd1b1ac03'),
(3,'matte','8c438828597cda39','37f16134456c1c4f'),
(3,'matte','8c818d4aaf043b93','21f8f1c7f3622d78'),
(3,'matte','92f5c5d9251fc194','04d05160d39e36a2'),
(3,'matte','95abd12a03ac5a47','1dd312bd6c41b8db'),
(3,'matte','979297b458c9043e','6f4f29affba80bc0'),
(3,'matte','98e16f16f68d1982','37f16134456c1c4f'),
(3,'matte','99d5efd2341e2ce4','1dd312bd6c41b8db'),
(3,'matte','a0cb1fc2a21872fc','6f4f29affba80bc0'),
(3,'matte','a5823bf1eab8dcbd','21f8f1c7f3622d78'),
(3,'matte','abab597f53d41820','168f43895d092359'),
(3,'matte','af607f0d620c67f7','168f43895d092359'),
(3,'matte','b082c21fe7a4a196','1dd312bd6c41b8db'),
(3,'matte','b96925bc33506563','1e9ee9f60b4983d5'),
(3,'matte','bb5bf2cf5abe59fa','1e9ee9f60b4983d5'),
(3,'matte','bc84f2438998d9bb','168f43895d092359'),
(3,'matte','cbd9cf94b112cc75','21f8f1c7f3622d78'),
(3,'matte','ce7759c4f0520bba','2c3b59ada54bda34'),
(3,'matte','df41db2e9ec17a52','00da7152d8261335'),
(3,'matte','e194ed6d0d6d0c4f','6f4f29affba80bc0'),
(3,'matte','e1b83827af43b563','37f16134456c1c4f'),
(3,'matte','ea9b1cc2eaee313b','1e9ee9f60b4983d5'),
(3,'matte','f298410339b3b603','21f8f1c7f3622d78'),
(3,'matte','f6abc4a875522944','6f4f29affba80bc0'),
(3,'matte','f7cd0bad8d38ede5','2c3b59ada54bda34'),
(3,'matte','f90c180ef98086cb','1c3ec64cd1b1ac03'),
(3,'matte','fb41fa16d6ac8a2c','6f4f29affba80bc0'),
(3,'matte','fc24d1a50fec300a','21f8f1c7f3622d78'),
(3,'matte','fd8b8c627061aa62','1c3ec64cd1b1ac03'),
(5,'matte','02d7b97cbc5fcd7e','00da7152d8261335'),
(5,'matte','0884c7c54755b90c','00da7152d8261335'),
(5,'matte','1cda5863408a4c3d','1c3ec64cd1b1ac03'),
(5,'matte','203d601b7e0cf7a3','00da7152d8261335'),
(5,'matte','214ebda0a83d76af','1c3ec64cd1b1ac03'),
(5,'matte','2e46c2ffe59dbe15','1e9ee9f60b4983d5'),
(5,'matte','3284b7f33e0d7d1b','04d05160d39e36a2'),
(5,'matte','3d9c91498b75c9da','04d05160d39e36a2'),
(5,'matte','3db1ae69aba6152e','2c3b59ada54bda34'),
(5,'matte','407d9cb6646a3064','00da7152d8261335'),
(5,'matte','40b9300cc16cbe5f','1dd312bd6c41b8db'),
(5,'matte','4e70ec22fb19a6c7','1e9ee9f60b4983d5'),
(5,'matte','5bef921ff4134f31','04d05160d39e36a2'),
(5,'matte','5fdbe314aa9cb6ce','1dd312bd6c41b8db'),
(5,'matte','60f17169080b5db3','168f43895d092359'),
(5,'matte','632bf8ccdb34d85b','2c3b59ada54bda34'),
(5,'matte','72017ce31638b7df','168f43895d092359'),
(5,'matte','7c48f8be1dda2162','2c3b59ada54bda34'),
(5,'matte','84a9e4b27382c2f7','37f16134456c1c4f'),
(5,'matte','87b6ea7c9c25bba7','37f16134456c1c4f'),
(5,'matte','8934ad4b69ca8bab','1c3ec64cd1b1ac03'),
(5,'matte','8c438828597cda39','37f16134456c1c4f'),
(5,'matte','8c818d4aaf043b93','21f8f1c7f3622d78'),
(5,'matte','92f5c5d9251fc194','04d05160d39e36a2'),
(5,'matte','95abd12a03ac5a47','1dd312bd6c41b8db'),
(5,'matte','979297b458c9043e','6f4f29affba80bc0'),
(5,'matte','98e16f16f68d1982','37f16134456c1c4f'),
(5,'matte','99d5efd2341e2ce4','1dd312bd6c41b8db'),
(5,'matte','a0cb1fc2a21872fc','6f4f29affba80bc0'),
(5,'matte','a5823bf1eab8dcbd','21f8f1c7f3622d78'),
(5,'matte','abab597f53d41820','168f43895d092359'),
(5,'matte','af607f0d620c67f7','168f43895d092359'),
(5,'matte','b082c21fe7a4a196','1dd312bd6c41b8db'),
(5,'matte','b96925bc33506563','1e9ee9f60b4983d5'),
(5,'matte','bb5bf2cf5abe59fa','1e9ee9f60b4983d5'),
(5,'matte','bc84f2438998d9bb','168f43895d092359'),
(5,'matte','cbd9cf94b112cc75','21f8f1c7f3622d78'),
(5,'matte','ce7759c4f0520bba','2c3b59ada54bda34'),
(5,'matte','df41db2e9ec17a52','00da7152d8261335'),
(5,'matte','e194ed6d0d6d0c4f','6f4f29affba80bc0'),
(5,'matte','e1b83827af43b563','37f16134456c1c4f'),
(5,'matte','ea9b1cc2eaee313b','1e9ee9f60b4983d5'),
(5,'matte','f298410339b3b603','21f8f1c7f3622d78'),
(5,'matte','f6abc4a875522944','6f4f29affba80bc0'),
(5,'matte','f7cd0bad8d38ede5','2c3b59ada54bda34'),
(5,'matte','f90c180ef98086cb','1c3ec64cd1b1ac03'),
(5,'matte','fb41fa16d6ac8a2c','6f4f29affba80bc0'),
(5,'matte','fc24d1a50fec300a','21f8f1c7f3622d78'),
(5,'matte','fd8b8c627061aa62','1c3ec64cd1b1ac03'),
(6,'matte','1d043ffea4096ed6','1be4f3fc1da45360'),
(6,'matte','2224f83d44180215','023ea44599d424f1'),
(6,'matte','2d3e7d46f5189e9d','023ea44599d424f1'),
(6,'matte','2e4e3789ed7a997d','161fed441131aaee'),
(6,'matte','51438d972c5dd758','025b5aaf14a289f3'),
(6,'matte','527f53049056fa8c','1c4cea68739e85ac'),
(6,'matte','549b111a93510572','1c4cea68739e85ac'),
(6,'matte','686c37fd5fd77fed','025b5aaf14a289f3'),
(6,'matte','6ca51763ac694603','1c4cea68739e85ac'),
(6,'matte','77d84ffaab2ff738','5107511e6c8806b8'),
(6,'matte','796321932a12dc06','5107511e6c8806b8'),
(6,'matte','7f6b301b2bd800a8','5565c442a3be1c66'),
(6,'matte','83026be0b36730d1','025b5aaf14a289f3'),
(6,'matte','923b3c74e8c6ec74','161fed441131aaee'),
(6,'matte','932b7e754e89d61e','1c4cea68739e85ac'),
(6,'matte','9a867213a0b4ad11','025b5aaf14a289f3'),
(6,'matte','9b94377c10689aa5','161fed441131aaee'),
(6,'matte','9c4758bcff21b9ef','5107511e6c8806b8'),
(6,'matte','9fe771e21e916991','161fed441131aaee'),
(6,'matte','a12f627fc91e5e22','5565c442a3be1c66'),
(6,'matte','ae04a9ad1a7519d6','5565c442a3be1c66'),
(6,'matte','b12536d37fb45ffc','5565c442a3be1c66'),
(6,'matte','b6cb6b412b7ee933','1be4f3fc1da45360'),
(6,'matte','c07e296963391af9','5107511e6c8806b8'),
(6,'matte','c65df23d82d0681e','78748fec82f8d084'),
(6,'matte','d0ccb21edf0dfb94','851a2293b01e0a78'),
(6,'matte','dfe3748d9a69f9ff','78748fec82f8d084'),
(6,'matte','e0199b99695bb7ba','023ea44599d424f1'),
(6,'matte','e499a7cfa4fab26e','1c4cea68739e85ac'),
(6,'matte','e628cf37065967ee','5565c442a3be1c66'),
(6,'matte','e7d0a5ba1b5bc4fa','78748fec82f8d084'),
(6,'matte','e887da201a9917a2','025b5aaf14a289f3'),
(6,'matte','f236e0a51f649e67','851a2293b01e0a78'),
(6,'svenska','e5361c5a90c3d3cd','6cb3948ad8df31a5');

create function aa_private.fm_concept_259(g smallint,s text,k text)
returns text language sql stable set search_path='' as $$
 select coalesce((select concept_key from aa_private.fm_concept_alias_259 a where (a.grade,a.subject,a.raw_key)=(g,s,k)),k)
$$;
revoke all on function aa_private.fm_concept_259(smallint,text,text) from public,anon,authenticated;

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
    select x.subject,aa_private.fm_concept_259(x.grade,x.subject,x.family_key) family_key,count(*) n from aa_private.fm_questions x
      where x.family_id=f and x.week=monday and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id group by 1,2
   ), subjects as (select used.subject,sum(n) n from used group by 1),
   prior as (
    select x.subject,aa_private.fm_concept_259(x.grade,x.subject,x.family_key) family_key,count(*) n,max(x.asked_at) last_at
    from aa_private.fm_questions x
    where x.family_id=f and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id
      and x.grade=who.grade and x.week>=monday-56 and x.week<monday
    group by 1,2
   )
   select x.* into c from aa_private.fm_catalog x left join used h on h.subject=x.subject and h.family_key=aa_private.fm_concept_259(x.grade,x.subject,x.family_key)
   left join subjects s on s.subject=x.subject
   left join prior p on p.subject=x.subject and p.family_key=aa_private.fm_concept_259(x.grade,x.subject,x.family_key) where x.active and x.grade=who.grade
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

-- Legacy week and frozen rows retain exactly the same lookup semantics. New weeks
-- rotate one concept per subject before returning to it; within that concept, variants rotate.
create or replace function aa_league.weekly_question_ids(w date) returns text[]
language sql stable set search_path='' as $$
 with legacy as (
  select p.id,p.subject,row_number() over(partition by p.subject order by md5('weekly-v1:'||p.id),p.id) n,
    count(*) over(partition by p.subject) c
  from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id where q.variant_of is null
 ), eligible as (
  select p.id,p.subject,d.family_key
  from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id
  join aa_league.duel_catalog d on d.source_id=p.id and d.active and d.subject=p.subject
  where not exists(select 1 from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement')
  and not exists(select 1 from aa_league.quality_superseded_259 x where x.old_id=q.id)
 ), concept_groups as (
  select subject,family_key,row_number() over(partition by subject order by md5('weekly-259-group:'||family_key),family_key) n,
   count(*) over(partition by subject) c
  from (select distinct subject,family_key from eligible) a
 ), variants as (
  select id,subject,family_key,row_number() over(partition by subject,family_key order by md5('weekly-259-item:'||id),id) n,
   count(*) over(partition by subject,family_key) c from eligible
 ), picked as (
  select id,subject from legacy where w<date '2026-12-28' and n=1+(((w-date '2026-12-21')/7%c)+c)%c
  union all
  select v.id,v.subject from concept_groups g join variants v using(subject,family_key)
   where w>=date '2026-12-28' and g.n=1+((w-date '2026-12-28')/7%g.c)
    and v.n=1+((w-date '2026-12-28')/7/g.c%v.c)
 )
 select coalesce((select question_ids from aa_league.weekly_rounds where week=w),
    (select array_agg(id order by md5(w::text||':'||subject),subject) from picked))
$$;



do $postflight$
begin
 if (select count(*) from aa_league.questions)<>1786 or (select count(*) from aa_league.weekly_pool)<>1786
 or (select count(*) from aa_league.duel_catalog where active)<>1628 or (select count(*) from aa_league.millionaire_catalog)<>1636
 or (select count(*) from aa_private.fm_catalog where active)<>3530 then raise exception 'Unexpected post-release catalog size';end if;
 if (select count(*) from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id join aa_league.duel_catalog d on d.source_id=p.id and d.active and d.subject=p.subject
 where not exists(select from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement')
 and not exists(select from aa_league.quality_superseded_259 x where x.old_id=q.id))<>1388 then raise exception 'Active weekly catalog lost coverage';end if;
 if exists(select from generate_series(date '2026-12-28',date '2027-12-27',interval '7 days') w where cardinality(aa_league.weekly_question_ids(w::date)) is distinct from 10) then raise exception 'Weekly selection incomplete';end if;
 if has_table_privilege('authenticated','aa_league.quality_superseded_259','select') or has_table_privilege('authenticated','aa_private.fm_concept_alias_259','select')
 or has_function_privilege('authenticated','aa_league.weekly_question_ids(date)','execute') then raise exception 'Unexpected public grants';end if;
end $postflight$;

commit;
