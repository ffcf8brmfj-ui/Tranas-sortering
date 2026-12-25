-- Kunskapsduellen 2.56: additive, separate from learning, points and weekly games.
create table aa_league.duel_catalog(
 id text primary key, source_id text not null unique, subject text not null, tier integer not null check(tier between 1 and 5),
 family_key text not null, prompt text not null, options text[] not null check(cardinality(options)=4),
 answer text not null check(answer=any(options)), explanation text not null check(length(explanation)>0)
);
create index duel_catalog_subject_tier on aa_league.duel_catalog(subject,tier);
create index duel_catalog_tier on aa_league.duel_catalog(tier);
create table aa_league.duel_ratings(
 member_id uuid primary key references aa_league.members(id) on delete restrict,
 rating integer not null default 1000, played integer not null default 0 check(played>=0),
 wins integer not null default 0 check(wins between 0 and played)
);
create table aa_league.duel_matches(
 id uuid primary key default gen_random_uuid(), group_id uuid not null references aa_league.groups(id) on delete restrict,
 challenger uuid not null references aa_league.members(id) on delete restrict,
 opponent uuid not null references aa_league.members(id) on delete restrict,
 invite_request uuid not null, state text not null default 'invited' check(state in ('invited','active','complete','declined','expired','cancelled')),
 created_at timestamptz not null default clock_timestamp(), accepted_at timestamptz, deadline timestamptz not null,
 closed_at timestamptz, winner uuid references aa_league.members(id) on delete restrict, reason text,
 unique(challenger,invite_request), check(challenger<>opponent),
 check(winner is null or winner in (challenger,opponent)),
 check((state='complete')=(winner is not null)),
 check((state in ('invited','active'))=(closed_at is null))
);
create index duel_matches_group_state on aa_league.duel_matches(group_id,state,deadline);
create index duel_matches_challenger on aa_league.duel_matches(challenger,created_at desc);
create index duel_matches_opponent on aa_league.duel_matches(opponent,created_at desc);
create table aa_league.duel_slots(
 member_id uuid primary key references aa_league.members(id) on delete restrict,
 match_id uuid not null references aa_league.duel_matches(id) on delete restrict
);
create index duel_slots_match on aa_league.duel_slots(match_id);
create table aa_league.duel_questions(
 match_id uuid not null references aa_league.duel_matches(id) on delete restrict,
 position integer not null check(position>0), question_id text not null, subject text not null,
 tier integer not null check(tier between 1 and 5), family_key text not null, prompt text not null,
 options text[] not null check(cardinality(options)=4), answer text not null check(answer=any(options)), explanation text not null,
 primary key(match_id,position), unique(match_id,question_id), unique(match_id,family_key)
);
create table aa_league.duel_answers(
 match_id uuid not null, member_id uuid not null references aa_league.members(id) on delete restrict,
 position integer not null, request_id uuid not null, selected text not null, correct boolean not null,
 answered_at timestamptz not null default clock_timestamp(),
 primary key(match_id,member_id,position), unique(match_id,member_id,request_id),
 foreign key(match_id,position) references aa_league.duel_questions(match_id,position) on delete restrict
);
create table aa_league.duel_rating_receipts(
 match_id uuid primary key references aa_league.duel_matches(id) on delete restrict,
 challenger uuid not null references aa_league.members(id) on delete restrict,
 opponent uuid not null references aa_league.members(id) on delete restrict,
 winner uuid not null references aa_league.members(id) on delete restrict,
 a_before integer not null, b_before integer not null, a_after integer not null, b_after integer not null,
 created_at timestamptz not null default clock_timestamp(),
 check(a_after-a_before=b_before-b_after), check(winner in(challenger,opponent))
);
alter table aa_league.duel_catalog enable row level security;
alter table aa_league.duel_ratings enable row level security;
alter table aa_league.duel_matches enable row level security;
alter table aa_league.duel_slots enable row level security;
alter table aa_league.duel_questions enable row level security;
alter table aa_league.duel_answers enable row level security;
alter table aa_league.duel_rating_receipts enable row level security;
revoke all on aa_league.duel_catalog,aa_league.duel_ratings,aa_league.duel_matches,aa_league.duel_slots,aa_league.duel_questions,aa_league.duel_answers,aa_league.duel_rating_receipts from public,anon,authenticated,service_role;

create function aa_league.duel_division(r integer) returns text language sql immutable set search_path='' as $$
 select case when r<900 then 'Brons' when r<1100 then 'Silver' when r<1300 then 'Guld' when r<1500 then 'Platina' when r<1700 then 'Diamant' else 'Legend' end
$$;
create function aa_league.duel_delta(a integer,b integer,a_wins boolean) returns integer language sql immutable set search_path='' as $$
 select round(32::numeric*((case when a_wins then 1 else 0 end)-1/(1+power(10::numeric,greatest(-16::numeric,least(16::numeric,(b::numeric-a::numeric)/400))))))::integer
$$;
-- Freeze a question and its option order in the match. The live catalog is not consulted for scoring.
create function aa_league.duel_pick(mid uuid,pos integer,wanted_tier integer,wanted_subject text default null)
 returns boolean language plpgsql set search_path='' as $$
begin
 insert into aa_league.duel_questions(match_id,position,question_id,subject,tier,family_key,prompt,options,answer,explanation)
 select mid,pos,c.id,c.subject,c.tier,c.family_key,c.prompt,array(select o from unnest(c.options) o order by random()),c.answer,c.explanation
 from aa_league.duel_catalog c
 where c.tier=wanted_tier and (wanted_subject is null or c.subject=wanted_subject)
 and not exists(select 1 from aa_league.duel_questions q where q.match_id=mid and q.family_key=c.family_key)
 order by random() limit 1;
 return found;
end $$;
create function aa_league.duel_close(mid uuid,new_state text,why text)
 returns void language plpgsql set search_path='' as $$
begin
 update aa_league.duel_matches set state=new_state,reason=why,closed_at=clock_timestamp() where id=mid and state in ('active','invited');
 delete from aa_league.duel_slots where match_id=mid;
end $$;
-- Must run under the group's transaction lock and locked match. No independently callable helper.
create function aa_league.duel_finish(mid uuid,winning_member uuid)
 returns void language plpgsql set search_path='' as $$
declare m aa_league.duel_matches%rowtype; a int; b int; delta int;
begin
 select * into m from aa_league.duel_matches where id=mid for update;
 if not found or m.state<>'active' or winning_member not in(m.challenger,m.opponent) then raise invalid_parameter_value;end if;
 if clock_timestamp()>=m.deadline then perform aa_league.duel_close(mid,'expired','deadline');return;end if;
 insert into aa_league.duel_ratings(member_id) select v from unnest(array[m.challenger,m.opponent]) v order by v on conflict(member_id) do nothing;
 perform 1 from aa_league.duel_ratings where member_id in(m.challenger,m.opponent) order by member_id for update;
 select rating into a from aa_league.duel_ratings where member_id=m.challenger;
 select rating into b from aa_league.duel_ratings where member_id=m.opponent;
 delta:=aa_league.duel_delta(a,b,winning_member=m.challenger);
 insert into aa_league.duel_rating_receipts(match_id,challenger,opponent,winner,a_before,b_before,a_after,b_after)
 values(mid,m.challenger,m.opponent,winning_member,a,b,a+delta,b-delta);
 update aa_league.duel_ratings set rating=case when member_id=m.challenger then a+delta else b-delta end,
 played=played+1,wins=wins+case when member_id=winning_member then 1 else 0 end where member_id in(m.challenger,m.opponent);
 update aa_league.duel_matches set state='complete',winner=winning_member,reason='winner',closed_at=clock_timestamp() where id=mid;
 delete from aa_league.duel_slots where match_id=mid;
end $$;
-- Participant-only detail. Before both finish the ordinary round, no correctness,
-- opponent selections or running scores. Tiebreak choices remain secret until completion.
create function aa_league.duel_detail(mid uuid,viewer uuid)
 returns jsonb language plpgsql set search_path='' as $$
declare m aa_league.duel_matches%rowtype; other uuid; mine int; theirs int; pos int; mx int; q jsonb; results jsonb; scores jsonb; receipt jsonb;
begin
 select * into m from aa_league.duel_matches where id=mid and viewer in(challenger,opponent);
 if not found then raise insufficient_privilege using message='Ingen åtkomst till duellen';end if;
 other:=case when viewer=m.challenger then m.opponent else m.challenger end;
 select count(*) into mine from aa_league.duel_answers where match_id=mid and member_id=viewer;
 select count(*) into theirs from aa_league.duel_answers where match_id=mid and member_id=other;
 select coalesce(max(position),0) into mx from aa_league.duel_questions where match_id=mid;
 if m.state='active' and mine<mx then
  pos:=mine+1;
  select jsonb_build_object('position',dq.position,'id',dq.question_id,'subject',dq.subject,'tier',dq.tier,'prompt',dq.prompt,'options',dq.options)
   into q from aa_league.duel_questions dq where dq.match_id=mid and dq.position=pos;
 end if;
 if mine>=10 and theirs>=10 and m.state in('active','complete') then
  select jsonb_build_object('mine',count(*) filter(where member_id=viewer and correct),'theirs',count(*) filter(where member_id=other and correct))
   into scores from aa_league.duel_answers where match_id=mid and position<=10;
 end if;
 if m.state='complete' then
  select coalesce(jsonb_agg(jsonb_build_object('position',d.position,'subject',d.subject,'tier',d.tier,'prompt',d.prompt,'options',d.options,
    'answer',d.answer,'explanation',d.explanation,'mine',a.selected,'theirs',b.selected,'my_correct',a.correct,'their_correct',b.correct) order by d.position),'[]')
   into results from aa_league.duel_questions d left join aa_league.duel_answers a on a.match_id=mid and a.position=d.position and a.member_id=viewer
    left join aa_league.duel_answers b on b.match_id=mid and b.position=d.position and b.member_id=other where d.match_id=mid;
  select jsonb_build_object('before',case when viewer=r.challenger then r.a_before else r.b_before end,
   'after',case when viewer=r.challenger then r.a_after else r.b_after end,
   'other_before',case when viewer=r.challenger then r.b_before else r.a_before end,
   'other_after',case when viewer=r.challenger then r.b_after else r.a_after end)
   into receipt from aa_league.duel_rating_receipts r where r.match_id=mid;
 end if;
 return jsonb_build_object('id',m.id,'state',m.state,'reason',m.reason,'incoming',viewer=m.opponent,'other',
  (select jsonb_build_object('id',o.id,'name',o.name,'avatar',o.avatar) from aa_league.members o where o.id=other),
  'created_at',m.created_at,'accepted_at',m.accepted_at,'deadline',m.deadline,'closed_at',m.closed_at,'winner',m.winner,
  'my_answered',mine,'their_answered',theirs,'question',q,'scores',scores,'results',results,'rating',receipt);
end $$;
create function aa_league.duel_lobby(gid uuid,viewer uuid,selected_match uuid)
 returns jsonb language plpgsql set search_path='' as $$
declare board jsonb; matches jsonb; active uuid; me jsonb; detail jsonb;
begin
 select coalesce(jsonb_agg(to_jsonb(z) order by z.place,z.name,z.id),'[]') into board from
 (select m.id,m.name,m.avatar,coalesce(r.rating,1000) rating,coalesce(r.played,0) played,coalesce(r.wins,0) wins,
  aa_league.duel_division(coalesce(r.rating,1000)) division,rank() over(order by coalesce(r.rating,1000) desc) place,
  exists(select 1 from aa_league.duel_slots s where s.member_id=m.id) busy
  from aa_league.members m left join aa_league.duel_ratings r on r.member_id=m.id where m.group_id=gid) z;
 select x into me from jsonb_array_elements(board) x where x->>'id'=viewer::text;
 select match_id into active from aa_league.duel_slots where member_id=viewer;
 select coalesce(jsonb_agg(to_jsonb(z) order by z.open desc,z.created_at desc,z.id),'[]') into matches from
 (select d.id,d.state,d.reason,d.created_at,d.deadline,d.closed_at,d.winner,viewer=d.opponent incoming,
   d.state in('invited','active') open, o.id other_id,o.name other_name,o.avatar other_avatar
   from aa_league.duel_matches d join aa_league.members o on o.id=case when d.challenger=viewer then d.opponent else d.challenger end
   where d.group_id=gid and viewer in(d.challenger,d.opponent) order by (d.state in('invited','active')) desc,d.created_at desc,d.id limit 60) z;
 selected_match:=coalesce(selected_match,active);
 if selected_match is not null then detail:=aa_league.duel_detail(selected_match,viewer);end if;
 return jsonb_build_object('member',viewer,'me',me,'group',(select name from aa_league.groups where id=gid),'server_time',clock_timestamp(),'active',active,'board',board,'matches',matches,'match',detail);
end $$;

create function aa_league.duel_action(p_action text,p_payload jsonb default '{}'::jsonb)
 returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m aa_league.members%rowtype; d aa_league.duel_matches%rowtype; q aa_league.duel_questions%rowtype;
 target uuid; mid uuid; req uuid; pos int; own_count int; a_count int; b_count int; a_score int; b_score int;
 last_pos int; a_correct boolean; b_correct boolean; sid text; step int; winner uuid; answer_text text; prior aa_league.duel_answers%rowtype;
begin
 -- Same live adult membership boundary as the weekly challenge, never trust client member IDs.
 if u is null or not aa_private.aa_session_active() or (auth.jwt()->>'is_anonymous') is distinct from 'true'
  or not exists(select 1 from auth.users x where x.id=u and x.is_anonymous)
  or exists(select 1 from aa_private.aa_devices x where x.user_id=u)
 then raise insufficient_privilege using message='Separat vuxensession krävs';end if;
 if p_action is null or p_action not in('status','invite','accept','decline','cancel','answer')
  or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>4000
 then raise invalid_parameter_value using message='Ogiltig duellåtgärd';end if;
 select mm.* into m from aa_league.devices dv join aa_league.members mm on mm.id=dv.member_id where dv.uid=u;
 if not found or (p_action<>'status' or p_payload ? 'member') and p_payload->>'member' is distinct from m.id::text then
  raise insufficient_privilege using message='Ingen giltig vuxenligamedlem';end if;
 -- All mutations and lazy timeouts within a private league serialize, even on multiple devices.
 -- Slots additionally enforce one active match per member at database level.
 perform pg_advisory_xact_lock(hashtextextended('duel:'||m.group_id::text,0));
 -- Re-check session/device after lock wait.
 if not aa_private.aa_session_active() or not exists(select 1 from aa_league.devices dv where dv.uid=u and dv.member_id=m.id)
  or exists(select 1 from aa_private.aa_devices x where x.user_id=u) then raise insufficient_privilege;end if;
 for mid in select id from aa_league.duel_matches where group_id=m.group_id and state in('invited','active') and deadline<=clock_timestamp() for update loop
  perform aa_league.duel_close(mid,'expired','deadline');
 end loop;
 mid:=null;
 if p_action='invite' then
  if jsonb_typeof(p_payload->'opponent') is distinct from 'string' or jsonb_typeof(p_payload->'request') is distinct from 'string' then raise invalid_parameter_value;end if;
  target:=(p_payload->>'opponent')::uuid;req:=(p_payload->>'request')::uuid;
  if target=m.id or not exists(select 1 from aa_league.members v where v.id=target and v.group_id=m.group_id) then raise insufficient_privilege using message='Motståndaren finns inte i din liga';end if;
  select * into d from aa_league.duel_matches where challenger=m.id and invite_request=req;
  if found then
   if d.opponent<>target then raise invalid_parameter_value;end if;mid:=d.id;
  else
   select id into mid from aa_league.duel_matches where group_id=m.group_id and state='invited'
    and ((challenger=m.id and opponent=target) or (challenger=target and opponent=m.id)) limit 1;
   if mid is null then
    if exists(select 1 from aa_league.duel_slots where member_id in(m.id,target)) then raise invalid_parameter_value using message='En spelare har redan en aktiv duell';end if;
    insert into aa_league.duel_matches(group_id,challenger,opponent,invite_request,deadline)
     values(m.group_id,m.id,target,req,clock_timestamp()+interval '24 hours') returning id into mid;
   end if;
  end if;
 elsif p_action<>'status' or p_payload ? 'match' then
  if jsonb_typeof(p_payload->'match') is distinct from 'string' then raise invalid_parameter_value;end if;
  mid:=(p_payload->>'match')::uuid;
  select * into d from aa_league.duel_matches where id=mid and group_id=m.group_id and m.id in(challenger,opponent) for update;
  if not found then raise insufficient_privilege using message='Ingen åtkomst till duellen';end if;
  if p_action='accept' then
   if d.opponent<>m.id then raise insufficient_privilege;end if;
   if d.state='invited' then
    if clock_timestamp()>=d.deadline then perform aa_league.duel_close(mid,'expired','deadline');
    else
     if exists(select 1 from aa_league.duel_slots where member_id in(d.challenger,d.opponent)) then raise invalid_parameter_value using message='En spelare har redan en aktiv duell';end if;
     insert into aa_league.duel_slots(member_id,match_id) values(d.challenger,mid),(d.opponent,mid);
     step:=0;
     for sid in select subject from (values('matte'),('logik'),('engelska'),('allmanbildning'),('geografi'),('historia'),('fysik'),('kemi'),('biologi'),('samhallskunskap')) s(subject) order by random() loop
      step:=step+1;
      if not aa_league.duel_pick(mid,step,(step+1)/2,sid) then raise invalid_parameter_value using message='Frågepoolen är inte redo';end if;
     end loop;
     update aa_league.duel_matches set state='active',accepted_at=clock_timestamp(),deadline=clock_timestamp()+interval '48 hours' where id=mid;
    end if;
   end if;
  elsif p_action in('decline','cancel') then
   if (p_action='decline' and m.id<>d.opponent) or (p_action='cancel' and m.id<>d.challenger) then raise insufficient_privilege;end if;
   if d.state='invited' then perform aa_league.duel_close(mid,case when p_action='decline' then 'declined' else 'cancelled' end,p_action);end if;
  elsif p_action='answer' and d.state='active' then
   if clock_timestamp()>=d.deadline then perform aa_league.duel_close(mid,'expired','deadline');
   else
    if jsonb_typeof(p_payload->'position') is distinct from 'number' or (p_payload->>'position') !~ '^[1-9][0-9]{0,3}$'
     or jsonb_typeof(p_payload->'question') is distinct from 'string' or jsonb_typeof(p_payload->'selected') is distinct from 'string'
     or jsonb_typeof(p_payload->'request') is distinct from 'string' then raise invalid_parameter_value;end if;
    pos:=(p_payload->>'position')::int;req:=(p_payload->>'request')::uuid;answer_text:=p_payload->>'selected';
    select * into q from aa_league.duel_questions where match_id=mid and position=pos;
    if not found or q.question_id is distinct from p_payload->>'question' or not(answer_text=any(q.options)) then raise invalid_parameter_value using message='Ogiltig fråga eller svar';end if;
    select * into prior from aa_league.duel_answers where match_id=mid and member_id=m.id and position=pos;
    if not found then
     select count(*) into own_count from aa_league.duel_answers where match_id=mid and member_id=m.id;
     if pos<>own_count+1 or exists(select 1 from aa_league.duel_answers where match_id=mid and member_id=m.id and request_id=req) then raise invalid_parameter_value using message='Fel frågeordning eller dubbelt svar';end if;
     insert into aa_league.duel_answers(match_id,member_id,position,request_id,selected,correct) values(mid,m.id,pos,req,answer_text,answer_text=q.answer);
     select count(*) filter(where member_id=d.challenger),count(*) filter(where member_id=d.opponent),
      count(*) filter(where member_id=d.challenger and position<=10 and correct),count(*) filter(where member_id=d.opponent and position<=10 and correct)
      into a_count,b_count,a_score,b_score from aa_league.duel_answers where match_id=mid;
     if clock_timestamp()>=d.deadline then perform aa_league.duel_close(mid,'expired','deadline');
     elsif a_count>=10 and b_count>=10 then
      if a_score<>b_score then winner:=case when a_score>b_score then d.challenger else d.opponent end;
      else
       select max(position) into last_pos from aa_league.duel_questions where match_id=mid;
       if last_pos=10 then
        if not aa_league.duel_pick(mid,11,3,null) then perform aa_league.duel_close(mid,'cancelled','pool_exhausted');end if;
       elsif a_count>=last_pos and b_count>=last_pos then
        select correct into a_correct from aa_league.duel_answers where match_id=mid and member_id=d.challenger and position=last_pos;
        select correct into b_correct from aa_league.duel_answers where match_id=mid and member_id=d.opponent and position=last_pos;
        if a_correct<>b_correct then winner:=case when a_correct then d.challenger else d.opponent end;
        elsif not aa_league.duel_pick(mid,last_pos+1,least(5,last_pos-7),null) then perform aa_league.duel_close(mid,'cancelled','pool_exhausted');end if;
       end if;
      end if;
      if winner is not null then perform aa_league.duel_finish(mid,winner);end if;
     end if;
    end if; -- Previously answered position is immutable; refresh current authoritative state, never re-grade.
   end if;
  end if;
 end if;
 return aa_league.duel_lobby(m.group_id,m.id,mid);
end $$;
create function public.aa_duel(p_action text,p_payload jsonb default '{}'::jsonb)
 returns jsonb language sql set search_path='' as $$select aa_league.duel_action(p_action,p_payload)$$;
revoke all on function aa_league.duel_division(integer),aa_league.duel_delta(integer,integer,boolean),aa_league.duel_pick(uuid,integer,integer,text),
 aa_league.duel_close(uuid,text,text),aa_league.duel_finish(uuid,uuid),aa_league.duel_detail(uuid,uuid),aa_league.duel_lobby(uuid,uuid,uuid),
 aa_league.duel_action(text,jsonb),public.aa_duel(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function aa_league.duel_action(text,jsonb),public.aa_duel(text,jsonb) to authenticated;
