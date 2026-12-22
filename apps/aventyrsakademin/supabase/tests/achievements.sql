begin;
do $test$
declare u1 uuid:=gen_random_uuid();u2 uuid:=gen_random_uuid();u3 uuid:=gen_random_uuid();u4 uuid:=gen_random_uuid();s4 uuid:=gen_random_uuid();s1 uuid:=gen_random_uuid();s2 uuid:=gen_random_uuid();s3 uuid:=gen_random_uuid();
 secret1 text:=replace(gen_random_uuid()::text,'-',''); secret2 text:=replace(gen_random_uuid()::text,'-',''); invite text:=replace(gen_random_uuid()::text,'-','');
 m1 uuid;m2 uuid;s jsonb;a jsonb;state jsonb;w date:=aa_league.weekly_week(now()); ids text[];sel text; i int;n int:=0;
begin
 insert into auth.users(id,is_anonymous) values(u1,true),(u2,true),(u3,false),(u4,true);
 insert into auth.sessions(id,user_id) values(s1,u1),(s2,u2),(s3,u3),(s4,u4);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u1,'session_id',s1,'role','authenticated','is_anonymous',true)::text,true);
 s:=public.aa_league('create',jsonb_build_object('name','Märkestest A','avatar','🦁','group','Märkestest','secret',secret1,'invite',invite));m1:=(s->'member'->>'id')::uuid;
 s:=public.aa_achievements(m1);
 assert s->>'diagnoses'='0' and s->>'perfect'='0' and s->>'levels'='0' and s->>'totalSubjects'='10' and s->'weeklyBest'='null'::jsonb and s->'bestCheckpoint'='null'::jsonb;n:=n+1;
 state:='{"active":"adult","subject":"matte","profiles":{"adult":{"progress":{"matte":{"blockIndex":0}}}},"leagueReceipts":[]}'::jsonb;
 for i in 1..5 loop
  select jsonb_agg(jsonb_build_object('id',q.id,'selected',q.answer) order by z.position) into a from aa_league.levels l cross join unnest(l.practice||l.diagnostic) with ordinality z(id,position) join aa_league.questions q on q.id=z.id where l.id='adult-matte-0'||i;
  state:=jsonb_set(state,'{leagueReceipts}',(state->'leagueReceipts')||jsonb_build_array(jsonb_build_object('level','adult-matte-0'||i,'answers',a)));
  state:=jsonb_set(state,'{profiles,adult,progress,matte,blockIndex}',to_jsonb(i));
  s:=public.aa_league('save',jsonb_build_object('revision',i-1,'state',state));assert (s->>'revision')::int=i;
 end loop;
 s:=public.aa_achievements(m1);assert s->>'levels'='5' and s->>'diagnoses'='1' and s->>'perfect'='1' and s->>'bestCheckpoint'='11' and s->>'subjects'='1' and s->>'completedSubjects'='0';n:=n+1;
 assert public.aa_achievements(m1)=s;n:=n+1;
 -- A past completed week is a synthetic fixture only; current week uses actual RPC responses.
 insert into aa_league.weekly_rounds(week,question_ids) values(w-7,aa_league.weekly_question_ids(w-7)) on conflict do nothing;
 insert into aa_league.weekly_attempts(member_id,week,results,started_at,completed_at) values(m1,w-7,array[true,true,true,true,true,true,true,true,false,false],now()-interval '7 days',now()-interval '7 days');
 ids:=aa_league.weekly_question_ids(w);a:=jsonb_build_object('member',m1,'week',w::text);
 s:=public.aa_weekly_challenge('start',a);
 for i in 1..9 loop
  select answer into sel from aa_league.weekly_pool where id=ids[i];
  s:=public.aa_weekly_challenge('answer',a||jsonb_build_object('index',i-1,'question',ids[i],'selected',sel));
 end loop;
 s:=public.aa_achievements(m1);assert s->>'weeklyCompleted'='1' and s->>'weeklyBest'='8' and s->>'weeklyImproved'='0';n:=n+1;
 select answer into sel from aa_league.weekly_pool where id=ids[10];
 s:=public.aa_weekly_challenge('answer',a||jsonb_build_object('index',9,'question',ids[10],'selected',sel));
 s:=public.aa_achievements(m1);assert s->>'weeklyCompleted'='2' and s->>'weeklyBest'='10' and s->>'weeklyImproved'='1';n:=n+1;
 assert public.aa_achievements(m1)=s;n:=n+1;
 execute 'set local role authenticated'; assert public.aa_achievements(m1)=s;n:=n+1;execute 'reset role';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u2,'session_id',s2,'role','authenticated','is_anonymous',true)::text,true);
 s:=public.aa_league('join',jsonb_build_object('name','Märkestest B','avatar','🦅','invite',invite,'secret',secret2));m2:=(s->'member'->>'id')::uuid;
 s:=public.aa_achievements(m2);assert s->>'levels'='0' and s->'weeklyBest'='null'::jsonb;n:=n+1;
 begin perform public.aa_achievements(m1);raise exception 'foreign player accepted';exception when insufficient_privilege then n:=n+1;end;
 delete from auth.sessions where id=s2;
 begin perform public.aa_achievements(m2);raise exception 'revoked session accepted';exception when insufficient_privilege then n:=n+1;end;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u3,'session_id',s3,'role','authenticated','is_anonymous',false)::text,true);
 begin perform public.aa_achievements(m1);raise exception 'parent allowed';exception when insufficient_privilege then n:=n+1;end;
 perform public.aa_create_family();sel:=(public.aa_new_pairing((public.aa_wallet_snapshot()->'profiles'->0->>'id')::uuid)->>'code');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u4,'session_id',s4,'role','authenticated','is_anonymous',true)::text,true);
 perform public.aa_pair_device(sel::uuid);insert into aa_league.devices(uid,member_id) values(u4,m1);
 begin perform public.aa_achievements(m1);raise exception 'paired child accepted';exception when insufficient_privilege then n:=n+1;end;
 assert not has_function_privilege('anon','public.aa_achievements(uuid)','execute');n:=n+1;
 assert not has_table_privilege('authenticated','aa_league.points','insert') and not has_table_privilege('authenticated','aa_league.weekly_attempts','update');n:=n+1;
 raise notice 'Passed % achievement checks',n;
end $test$;
select 'Achievements SQL tests passed' as result;
rollback;
