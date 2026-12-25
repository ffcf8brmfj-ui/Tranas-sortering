-- Family mission: separate opt-in cooperative game; no wallet or league scores are written.
create table aa_private.fm_catalog (
 grade smallint not null check(grade in(3,5,6,20)), id text not null,
 subject text not null, tier smallint not null check(tier between 1 and 5),
 family_key text not null, prompt text not null, options text[] not null,
 answer text not null, explanation text not null,
 primary key(grade,id), check(cardinality(options)=4 and answer=any(options))
);
create table aa_private.fm_settings (
 family_id uuid primary key references aa_private.aa_families(id) on delete restrict,
 enabled boolean not null default true,
 next_goal integer not null check(next_goal between 5 and 10000),
 next_reward text not null check(char_length(next_reward)<=160),
 next_bonus boolean not null default false
);
create table aa_private.fm_weeks (
 family_id uuid not null references aa_private.fm_settings(family_id) on delete restrict,
 week date not null, goal integer not null check(goal between 5 and 10000),
 reward text not null, bonus boolean not null, points bigint not null default 0 check(points>=0),
 celebrated boolean not null default false,
 primary key(family_id,week)
);
create table aa_private.fm_adults (
 member_id uuid primary key references aa_league.members(id) on delete restrict,
 family_id uuid not null references aa_private.fm_settings(family_id) on delete restrict,
 revoked_at timestamptz
);
create index fm_adults_family_idx on aa_private.fm_adults(family_id) where revoked_at is null;
create table aa_private.fm_invites (
 code uuid primary key default gen_random_uuid(),
 family_id uuid not null references aa_private.fm_settings(family_id) on delete restrict,
 expires_at timestamptz not null default (now()+interval '24 hours'),
 redeemed_by uuid references aa_league.members(id), cancelled boolean not null default false
);
create index fm_invites_family_idx on aa_private.fm_invites(family_id);
create table aa_private.fm_questions (
 token uuid primary key default gen_random_uuid(), family_id uuid not null, week date not null,
 actor_kind text not null check(actor_kind in('parent','child','adult')), actor_id uuid not null,
 grade smallint not null, source_id text not null, subject text not null, family_key text not null,
 prompt text not null, options text[] not null, answer text not null, explanation text not null,
 asked_at timestamptz not null default clock_timestamp(), selected text, answered_at timestamptz,
 correct boolean generated always as (case when selected is null then null else selected=answer end) stored,
 foreign key(family_id,week) references aa_private.fm_weeks(family_id,week) on delete restrict,
 check(cardinality(options)=4 and answer=any(options)),
 check((selected is null)=(answered_at is null)), check(selected is null or selected=any(options))
);
create unique index fm_one_pending on aa_private.fm_questions(family_id,week,actor_kind,actor_id) where answered_at is null;
create index fm_actor_history on aa_private.fm_questions(family_id,week,actor_kind,actor_id,asked_at desc);
create index fm_actor_groups on aa_private.fm_questions(family_id,week,actor_kind,actor_id,subject,family_key);
alter table aa_private.fm_catalog enable row level security;
alter table aa_private.fm_settings enable row level security;
alter table aa_private.fm_weeks enable row level security;
alter table aa_private.fm_adults enable row level security;
alter table aa_private.fm_invites enable row level security;
alter table aa_private.fm_questions enable row level security;
revoke all on aa_private.fm_catalog,aa_private.fm_settings,aa_private.fm_weeks,aa_private.fm_adults,aa_private.fm_invites,aa_private.fm_questions from public,anon,authenticated;

-- Derive identity from active server session and existing authorized device/account.
-- Revoked or test child devices never fall through into the adult league.
create function aa_private.fm_identity()
returns table(family_id uuid, actor_id uuid, actor_kind text, grade smallint, label text)
language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); anonymous boolean; m uuid;
begin
 if u is null or not aa_private.aa_session_active() then raise insufficient_privilege using message='Giltig inloggning krävs';end if;
 select x.is_anonymous into anonymous from auth.users x where x.id=u;
 if not found or (auth.jwt()->>'is_anonymous') is distinct from anonymous::text then raise insufficient_privilege;end if;
 if not anonymous then
  return query select f.id,u,'parent'::text,20::smallint,'Förälder'::text from aa_private.aa_families f where f.owner_id=u and not f.test_mode;
  if not found then raise insufficient_privilege using message='Skapa familjen på föräldrakontot först';end if;
 elsif exists(select 1 from aa_private.aa_devices d where d.user_id=u) then
  return query select p.family_id,p.id,'child'::text,p.grade,p.label from aa_private.aa_devices d
  join aa_private.aa_profiles p on p.id=d.profile_id join aa_private.aa_families f on f.id=p.family_id
  where d.user_id=u and d.revoked_at is null and not f.test_mode;
  if not found then raise insufficient_privilege using message='Ingen aktiv barnkoppling';end if;
 else
  select d.member_id into m from aa_league.devices d where d.uid=u;
  if m is null then raise insufficient_privilege using message='Koppla barnprofilen eller logga in i Mästarligan';end if;
  return query select f.id,m,'adult'::text,20::smallint,l.name from aa_league.members l
  left join aa_private.fm_adults a on a.member_id=l.id and a.revoked_at is null
  left join aa_private.aa_families f on f.id=a.family_id and not f.test_mode where l.id=m;
  if not found then raise insufficient_privilege;end if;
 end if;
end $$;
revoke all on function aa_private.fm_identity() from public,anon,authenticated;

create function aa_private.fm_api(p_action text, p_payload jsonb)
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
   -- Least-used subject then least-used question family; once exhausted repeat without a contribution cap.
   -- One row per group chosen randomly; tiers are mixed within the verified age-specific pool.
   with used as (
    select x.subject,x.family_key,count(*) n from aa_private.fm_questions x
      where x.family_id=f and x.week=monday and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id group by 1,2
   ), subjects as (select used.subject,sum(n) n from used group by 1)
   select x.* into c from aa_private.fm_catalog x left join used h on h.subject=x.subject and h.family_key=x.family_key
   left join subjects s on s.subject=x.subject where x.grade=who.grade
   order by coalesce(s.n,0),coalesce(h.n,0),random() limit 1;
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
revoke all on function aa_private.fm_api(text,jsonb) from public,anon,authenticated;
grant execute on function aa_private.fm_api(text,jsonb) to authenticated;
-- Public boundary remains INVOKER, restricted to existing authenticated sessions.
create function public.aa_family_mission(p_action text,p_payload jsonb default '{}'::jsonb)
returns jsonb language sql security invoker set search_path='' as $$select aa_private.fm_api(p_action,p_payload)$$;
revoke all on function public.aa_family_mission(text,jsonb) from public,anon,authenticated;
grant execute on function public.aa_family_mission(text,jsonb) to authenticated;
