-- Production-safe synthetic fixtures: all data and catalog mutations rolled back.
begin;
do $test$
declare
 u uuid[]:=array[gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()];
 s uuid[]:=array[gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()];
 m uuid[]:=array[gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()];
 g uuid[]:=array[gen_random_uuid(),gen_random_uuid()];
 n int:=0;i int;j int;z int; r jsonb;r2 jsonb;payload jsonb; req uuid;v_match uuid;pending uuid;next_match uuid;
 q aa_league.duel_questions%rowtype; a_before int;b_before int;delta int;denied boolean; old_prompt text; old_points bigint;old_week bigint;old_wallet bigint;
begin
 assert (select count(*) from aa_league.duel_catalog)=1628;
 assert (select count(distinct family_key) from aa_league.duel_catalog where tier=5)=100;
 assert (select count(*) from aa_league.duel_catalog d join aa_league.millionaire_catalog c on c.id=d.source_id and c.subject=d.subject and c.tier=d.tier and c.answer=d.answer and c.options=d.options)=1628;
 assert not exists(select 1 from pg_class c join pg_namespace ns on ns.oid=c.relnamespace where ns.nspname='aa_league' and c.relname like 'duel_%' and c.relkind='r' and not c.relrowsecurity);
 assert not exists(select 1 from pg_class c join pg_namespace ns on ns.oid=c.relnamespace where ns.nspname='aa_league' and c.relname like 'duel_%' and c.relkind='r' and (has_table_privilege('authenticated',c.oid,'select,insert,update,delete') or has_table_privilege('anon',c.oid,'select,insert,update,delete')));
 assert not has_function_privilege('anon','public.aa_duel(text,jsonb)','execute');
 assert has_function_privilege('authenticated','public.aa_duel(text,jsonb)','execute');
 assert not has_function_privilege('authenticated','aa_league.duel_detail(uuid,uuid)','execute');
 assert not has_function_privilege('authenticated','aa_league.duel_finish(uuid,uuid)','execute');
 n:=n+9;
 assert aa_league.duel_delta(1000,1000,true)=16 and aa_league.duel_delta(1000,1000,false)=-16;
 assert aa_league.duel_delta(800,1200,true)=29 and aa_league.duel_delta(1200,800,false)=-29;
 assert array(select aa_league.duel_division(x) from unnest(array[899,900,1099,1100,1299,1300,1499,1500,1699,1700]) x)
 =array['Brons','Silver','Silver','Guld','Guld','Platina','Platina','Diamant','Diamant','Legend'];
 n:=n+3;
 select count(*) into old_points from aa_league.points;select count(*) into old_week from aa_league.weekly_attempts;select count(*) into old_wallet from aa_private.aa_star_transactions;
 for i in 1..7 loop
  insert into auth.users(id,is_anonymous) values(u[i],true);
  insert into auth.sessions(id,user_id) values(s[i],u[i]);
 end loop;
 for i in 1..2 loop insert into aa_league.groups(id,name,invite_hash) values(g[i],'Synthetic duel '||i,sha256(convert_to(g[i]::text,'UTF8')));end loop;
 for i in 1..5 loop
  insert into aa_league.members(id,group_id,name,avatar,access_hash) values(m[i],g[case when i=5 then 2 else 1 end],'Duel test '||i,'🦁',sha256(convert_to(m[i]::text,'UTF8')));
  insert into aa_league.devices(uid,member_id) values(u[i],m[i]);
 end loop;
 -- Sixth user is a second device for player 1. Seventh has no league.
 insert into aa_league.devices(uid,member_id) values(u[6],m[1]);
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[7],'session_id',s[7],'is_anonymous',true,'role','authenticated')::text,true);
 denied:=false;begin perform public.aa_duel('status','{}');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'session_id',gen_random_uuid(),'is_anonymous',true,'role','authenticated')::text,true);
 denied:=false;begin perform public.aa_duel('status','{}');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'session_id',s[1],'is_anonymous',false,'role','authenticated')::text,true);
 denied:=false;begin perform public.aa_duel('status','{}');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'session_id',s[1],'is_anonymous',true,'role','authenticated')::text,true);
 r:=public.aa_duel('status','{}');assert r->>'member'=m[1]::text and jsonb_array_length(r->'board')=4 and r->'me'->>'rating'='1000' and r->'me'->>'division'='Silver' and r->'me'->>'place'='1';n:=n+1;
 denied:=false;begin perform public.aa_duel('invite',jsonb_build_object('member',m[1],'opponent',m[1],'request',gen_random_uuid()));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 denied:=false;begin perform public.aa_duel('invite',jsonb_build_object('member',m[1],'opponent',m[5],'request',gen_random_uuid()));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 denied:=false;begin perform public.aa_duel('status',jsonb_build_object('member',m[2]));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 req:=gen_random_uuid();payload:=jsonb_build_object('member',m[1],'opponent',m[2],'request',req);
 r:=public.aa_duel('invite',payload);v_match:=(r->'match'->>'id')::uuid;
 assert r->'match'->>'state'='invited' and r->'match'->'question'='null'::jsonb;
 assert (r->'match'->>'deadline')::timestamptz-(r->'match'->>'created_at')::timestamptz between interval '23 hours 59 minutes' and interval '24 hours 1 minute';
 r2:=public.aa_duel('invite',payload);assert r2->'match'->>'id'=v_match::text;
 r2:=public.aa_duel('invite',payload||jsonb_build_object('request',gen_random_uuid()));assert r2->'match'->>'id'=v_match::text;n:=n+4;
 r:=public.aa_duel('invite',jsonb_build_object('member',m[1],'opponent',m[3],'request',gen_random_uuid()));pending:=(r->'match'->>'id')::uuid;
 denied:=false;begin perform public.aa_duel('accept',jsonb_build_object('member',m[1],'match',v_match));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 for i in 3..5 loop
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u[i],'session_id',s[i],'is_anonymous',true,'role','authenticated')::text,true);
  denied:=false;begin perform public.aa_duel('status',jsonb_build_object('member',m[i],'match',v_match));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 end loop;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[2],'session_id',s[2],'is_anonymous',true,'role','authenticated')::text,true);
 r:=public.aa_duel('invite',jsonb_build_object('member',m[2],'opponent',m[1],'request',gen_random_uuid()));assert r->'match'->>'id'=v_match::text;n:=n+1;
 r:=public.aa_duel('accept',jsonb_build_object('member',m[2],'match',v_match));
 assert r->'match'->>'state'='active' and (r->'match'->>'deadline')::timestamptz-(r->'match'->>'accepted_at')::timestamptz between interval '47 hours 59 minutes' and interval '48 hours 1 minute';
 assert not (r->'match'->'question' ? 'answer') and not (r->'match'->'question' ? 'explanation') and r->'match'->'results'='null'::jsonb;
 r2:=public.aa_duel('accept',jsonb_build_object('member',m[2],'match',v_match));assert r2->'match'->'question'=r->'match'->'question';n:=n+3;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'session_id',s[1],'is_anonymous',true,'role','authenticated')::text,true);
 r2:=public.aa_duel('status',jsonb_build_object('member',m[1],'match',v_match));assert r2->'match'->'question'=r->'match'->'question';n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[3],'session_id',s[3],'is_anonymous',true,'role','authenticated')::text,true);
 denied:=false;begin perform public.aa_duel('accept',jsonb_build_object('member',m[3],'match',pending));exception when invalid_parameter_value then denied:=true;end;assert denied;n:=n+1;
 r:=public.aa_duel('decline',jsonb_build_object('member',m[3],'match',pending));assert r->'match'->>'state'='declined';n:=n+1;
 reset role;
 assert (select count(*) from aa_league.duel_slots where aa_league.duel_slots.match_id=v_match)=2;
 assert (select count(distinct subject) from aa_league.duel_questions dq where dq.match_id=v_match)=10;
 assert (select array_agg(tier order by position) from aa_league.duel_questions dq where dq.match_id=v_match)=array[1,1,2,2,3,3,4,4,5,5];
 select * into q from aa_league.duel_questions dq where dq.match_id=v_match and position=1;
 old_prompt:=q.prompt;update aa_league.duel_catalog set prompt='Synthetic changed source' where id=q.question_id;
 assert (select prompt from aa_league.duel_questions dq where dq.match_id=v_match and position=1)=old_prompt;n:=n+4;
 -- Invalid order and answer; all real questions answered by two mock participants.
 select * into q from aa_league.duel_questions dq where dq.match_id=v_match and position=2;
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'session_id',s[1],'is_anonymous',true,'role','authenticated')::text,true);
 denied:=false;begin perform public.aa_duel('answer',jsonb_build_object('member',m[1],'match',v_match,'position',2,'question',q.question_id,'selected',q.answer,'request',gen_random_uuid()));exception when invalid_parameter_value then denied:=true;end;assert denied;n:=n+1;
 reset role;
 for i in 1..2 loop
  for j in 1..10 loop
   select * into q from aa_league.duel_questions dq where dq.match_id=v_match and position=j;
   execute 'set local role authenticated';
   perform set_config('request.jwt.claims',jsonb_build_object('sub',u[i],'session_id',s[i],'is_anonymous',true,'role','authenticated')::text,true);
   payload:=jsonb_build_object('member',m[i],'match',v_match,'position',j,'question',q.question_id,'selected',q.answer,'request',gen_random_uuid());
   if i=1 and j=1 then
    denied:=false;begin perform public.aa_duel('answer',payload||jsonb_build_object('selected','invalid answer'));exception when invalid_parameter_value then denied:=true;end;assert denied;n:=n+1;
   end if;
   r:=public.aa_duel('answer',payload);
   assert (r->'match'->>'my_answered')::int=j and r->'match'->'results'='null'::jsonb;
   if i=1 or j<10 then assert r->'match'->'scores'='null'::jsonb;end if;
   if i=1 and j=1 then
    -- A second signed-in device for the same player retries, attempting a changed choice.
    perform set_config('request.jwt.claims',jsonb_build_object('sub',u[6],'session_id',s[6],'is_anonymous',true,'role','authenticated')::text,true);
    r2:=public.aa_duel('answer',payload);assert r2->'match'->>'my_answered'='1';
    r2:=public.aa_duel('answer',payload||jsonb_build_object('selected',(select o from unnest(q.options) o where o<>q.answer limit 1),'request',gen_random_uuid()));
    assert r2->'match'->>'my_answered'='1';n:=n+2;
   end if;
   reset role;n:=n+1;
  end loop;
  if i=1 then assert r->'match'->'question'='null'::jsonb and r->'match'->'scores'='null'::jsonb;n:=n+1;end if;
 end loop;
 assert r->'match'->'scores'='{"mine":10,"theirs":10}'::jsonb and r->'match'->'question'->>'tier'='3' and r->'match'->'question'->>'position'='11';n:=n+1;
 for j in 11..13 loop
  select * into q from aa_league.duel_questions dq where dq.match_id=v_match and position=j;
  assert q.tier=j-8;
  for i in 1..2 loop
   execute 'set local role authenticated';
   perform set_config('request.jwt.claims',jsonb_build_object('sub',u[i],'session_id',s[i],'is_anonymous',true,'role','authenticated')::text,true);
   payload:=jsonb_build_object('member',m[i],'match',v_match,'position',j,'question',q.question_id,
    'selected',case when j=12 or (j=13 and i=2) then (select o from unnest(q.options) o where o<>q.answer limit 1) else q.answer end,'request',gen_random_uuid());
   r:=public.aa_duel('answer',payload);
   if i=1 then assert r->'match'->>'state'='active' and r->'match'->'question'='null'::jsonb and r->'match'->'results'='null'::jsonb;end if;
   if j=13 and i=2 then assert r->'match'->>'state'='complete' and r->'match'->>'winner'=m[1]::text and jsonb_array_length(r->'match'->'results')=13 and r->'match'->'rating'->>'after'='984';end if;
   reset role;n:=n+1;
  end loop;
 end loop;
 assert (select rating from aa_league.duel_ratings where member_id=m[1])=1016 and (select rating from aa_league.duel_ratings where member_id=m[2])=984;
 assert (select count(*) from aa_league.duel_rating_receipts rr where rr.match_id=v_match)=1;
 assert not exists(select 1 from aa_league.duel_slots sl where sl.match_id=v_match);
 execute 'set local role authenticated';r2:=public.aa_duel('answer',payload);assert r2->'match'->'rating'=r->'match'->'rating';reset role;
 assert (select count(*) from aa_league.duel_rating_receipts rr where rr.match_id=v_match)=1;n:=n+5;
 -- Uneven Elo and win in ordinary round, no tiebreaker.
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'session_id',s[1],'is_anonymous',true,'role','authenticated')::text,true);
 r:=public.aa_duel('invite',jsonb_build_object('member',m[1],'opponent',m[2],'request',gen_random_uuid()));next_match:=(r->'match'->>'id')::uuid;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[2],'session_id',s[2],'is_anonymous',true,'role','authenticated')::text,true);
 perform public.aa_duel('accept',jsonb_build_object('member',m[2],'match',next_match));reset role;
 for i in 1..2 loop
  for j in 1..10 loop
   select * into q from aa_league.duel_questions dq where dq.match_id=next_match and position=j;
   execute 'set local role authenticated';
   perform set_config('request.jwt.claims',jsonb_build_object('sub',u[i],'session_id',s[i],'is_anonymous',true,'role','authenticated')::text,true);
   r:=public.aa_duel('answer',jsonb_build_object('member',m[i],'match',next_match,'position',j,'question',q.question_id,
      'selected',case when i=1 then (select o from unnest(q.options) o where o<>q.answer limit 1) else q.answer end,'request',gen_random_uuid()));
   reset role;
  end loop;
 end loop;
 delta:=aa_league.duel_delta(1016,984,false);
 assert r->'match'->>'state'='complete' and r->'match'->>'winner'=m[2]::text and jsonb_array_length(r->'match'->'results')=10;
 assert (select rating from aa_league.duel_ratings where member_id=m[1])=1016+delta and (select rating from aa_league.duel_ratings where member_id=m[2])=984-delta;n:=n+2;
 -- Expiration of accepted and pending games, no Elo changes. Outgoing cancellation.
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'session_id',s[1],'is_anonymous',true,'role','authenticated')::text,true);
 r:=public.aa_duel('invite',jsonb_build_object('member',m[1],'opponent',m[2],'request',gen_random_uuid()));next_match:=(r->'match'->>'id')::uuid;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[2],'session_id',s[2],'is_anonymous',true,'role','authenticated')::text,true);
 perform public.aa_duel('accept',jsonb_build_object('member',m[2],'match',next_match));reset role;
 update aa_league.duel_matches set deadline=clock_timestamp()-interval '1 second' where id=next_match;
 select * into q from aa_league.duel_questions dq where dq.match_id=next_match and position=1;
 execute 'set local role authenticated';
 r:=public.aa_duel('answer',jsonb_build_object('member',m[2],'match',next_match,'position',1,'question',q.question_id,'selected',q.answer,'request',gen_random_uuid()));
 assert r->'match'->>'state'='expired' and r->'match'->'rating'='null'::jsonb;reset role;
 assert not exists(select 1 from aa_league.duel_answers da where da.match_id=next_match);
 assert not exists(select 1 from aa_league.duel_slots sl where sl.match_id=next_match);
 assert not exists(select 1 from aa_league.duel_rating_receipts rr where rr.match_id=next_match);n:=n+4;
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'session_id',s[1],'is_anonymous',true,'role','authenticated')::text,true);
 r:=public.aa_duel('invite',jsonb_build_object('member',m[1],'opponent',m[2],'request',gen_random_uuid()));next_match:=(r->'match'->>'id')::uuid;
 r:=public.aa_duel('cancel',jsonb_build_object('member',m[1],'match',next_match));assert r->'match'->>'state'='cancelled';n:=n+1;
 r:=public.aa_duel('invite',jsonb_build_object('member',m[1],'opponent',m[2],'request',gen_random_uuid()));next_match:=(r->'match'->>'id')::uuid;reset role;
 update aa_league.duel_matches set deadline=clock_timestamp()-interval '1 second' where id=next_match;
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u[2],'session_id',s[2],'is_anonymous',true,'role','authenticated')::text,true);
 r:=public.aa_duel('accept',jsonb_build_object('member',m[2],'match',next_match));assert r->'match'->>'state'='expired';reset role;n:=n+1;
 assert (select count(*) from aa_league.duel_rating_receipts rr where rr.challenger=m[1])=2;
 assert (select count(*) from aa_league.points)=old_points and (select count(*) from aa_league.weekly_attempts)=old_week and (select count(*) from aa_private.aa_star_transactions)=old_wallet;n:=n+2;
 perform set_config('aa.duel_test_count',n::text,true);
end $test$;
select current_setting('aa.duel_test_count')::int as passed_scenarios;
rollback;
