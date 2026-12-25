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

