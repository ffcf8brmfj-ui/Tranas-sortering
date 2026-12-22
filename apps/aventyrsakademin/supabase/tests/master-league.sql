begin;
do $test$
declare u1 uuid:=gen_random_uuid();u2 uuid:=gen_random_uuid();u3 uuid:=gen_random_uuid();u4 uuid:=gen_random_uuid();u5 uuid:=gen_random_uuid(); secret1 text:=replace(gen_random_uuid()::text,'-',''); secret2 text:=replace(gen_random_uuid()::text,'-',''); secret3 text:=replace(gen_random_uuid()::text,'-',''); invite1 text:=replace(gen_random_uuid()::text,'-',''); invite2 text:=replace(gen_random_uuid()::text,'-',''); m1 uuid;m2 uuid;s jsonb;a jsonb;state jsonb;bad jsonb;idx integer; i integer; b jsonb; r jsonb; n int:=0;
begin
 insert into auth.users(id,is_anonymous) values(u1,true),(u2,true),(u3,true),(u4,true),(u5,false);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u1,'role','authenticated','is_anonymous',true)::text,true);
 s:=public.aa_league('snapshot');assert s->'member'='null'::jsonb;n:=n+1;
 s:=public.aa_league('create',jsonb_build_object('name','Spelare A','avatar','🦁','group','Testliga A','secret',secret1,'invite',invite1));m1:=(s->'member'->>'id')::uuid;assert s->>'group'='Testliga A';assert (s->'member'->>'owner')::boolean;n:=n+1;
 s:=public.aa_league('create',jsonb_build_object('name','Dublett'));assert (s->'member'->>'id')::uuid=m1;n:=n+1;
 select jsonb_agg(jsonb_build_object('id',q.id,'selected',q.answer) order by z.position) into a from aa_league.levels l cross join unnest(l.practice) with ordinality z(id,position) join aa_league.questions q on q.id=z.id where l.id='adult-matte-01';
 state:=jsonb_build_object('active','adult','subject','matte','profiles',jsonb_build_object('adult',jsonb_build_object('progress',jsonb_build_object('matte',jsonb_build_object('blockIndex',1)))),'leagueReceipts',jsonb_build_array(jsonb_build_object('level','adult-matte-01','answers',a)));
 s:=public.aa_league('save',jsonb_build_object('revision',0,'state',state));assert (s->>'revision')::int=1;assert (s->'board'->0->>'stars')::int=6;n:=n+1;
 s:=public.aa_league('save',jsonb_build_object('revision',0,'state',state));assert (s->>'revision')::int=1;assert (s->'board'->0->>'stars')::int=6;n:=n+1;
 s:=public.aa_league('save',jsonb_build_object('revision',0,'state',state||'{"subject":"historia"}'::jsonb));assert (s->>'conflict')::boolean;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u2,'role','authenticated','is_anonymous',true)::text,true);
 s:=public.aa_league('join',jsonb_build_object('name','Spelare B','avatar','🦅','invite',invite1,'secret',secret2));m2:=(s->'member'->>'id')::uuid;assert m1<>m2;assert jsonb_array_length(s->'board')=2;assert s->'state'='{}'::jsonb;n:=n+1;
 begin perform public.aa_league('invite',jsonb_build_object('invite',invite2));raise exception 'member rotated code';exception when insufficient_privilege then n:=n+1;end;
 bad:=jsonb_set(state,'{leagueReceipts,0,answers,0,selected}','"not an option"');begin perform public.aa_league('save',jsonb_build_object('revision',0,'state',bad));raise exception 'bad answer accepted';exception when invalid_parameter_value then n:=n+1;end;
 bad:=jsonb_set(state,'{leagueReceipts,0,level}','"adult-matte-02"');begin perform public.aa_league('save',jsonb_build_object('revision',0,'state',bad));raise exception 'skipped level';exception when invalid_parameter_value then n:=n+1;end;
 bad:=jsonb_set(state,'{profiles,adult,progress,matte,blockIndex}','2');begin perform public.aa_league('save',jsonb_build_object('revision',0,'state',bad));raise exception 'fake progress accepted';exception when invalid_parameter_value then n:=n+1;end;
 s:=public.aa_league('save',jsonb_build_object('revision',0,'state',state));assert (s->'board'->0->>'stars')::int=6;assert (s->'board'->1->>'stars')::int=6;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u3,'role','authenticated','is_anonymous',true)::text,true);
 s:=public.aa_league('create',jsonb_build_object('name','Spelare C','avatar','🐻','group','Testliga B','secret',secret3,'invite',invite2));assert jsonb_array_length(s->'board')=1;assert (s->'board'->0->>'stars')::int=0;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u4,'role','authenticated','is_anonymous',true)::text,true);
 begin perform public.aa_league('connect',jsonb_build_object('secret',invite1));raise exception 'invite can login';exception when insufficient_privilege then n:=n+1;end;
 s:=public.aa_league('connect',jsonb_build_object('secret',secret1));assert (s->'member'->>'id')::uuid=m1;assert s->'state'=state;n:=n+1;
 -- Complete remaining first stage, verify checkpoint rejects <4/5.
 for idx in 2..5 loop
  select jsonb_agg(jsonb_build_object('id',q.id,'selected',q.answer) order by z.position) into a from aa_league.levels l cross join unnest(l.practice||l.diagnostic) with ordinality z(id,position) join aa_league.questions q on q.id=z.id where l.id='adult-matte-0'||idx;
  r:=jsonb_build_object('level','adult-matte-0'||idx,'answers',a);state:=jsonb_set(state,'{leagueReceipts}',(state->'leagueReceipts')||jsonb_build_array(r));state:=jsonb_set(state,'{profiles,adult,progress,matte,blockIndex}',to_jsonb(idx));
  if idx=5 then
   bad:=state;for i in 6..7 loop select to_jsonb(o) into b from aa_league.questions q cross join unnest(q.options) o where q.id=a->i->>'id' and o<>q.answer limit 1;bad:=jsonb_set(bad,array['leagueReceipts','4','answers',i::text,'selected'],b);end loop;
   begin perform public.aa_league('save',jsonb_build_object('revision',idx-1,'state',bad));raise exception 'failed diagnosis accepted';exception when invalid_parameter_value then n:=n+1;end;
  end if;
  s:=public.aa_league('save',jsonb_build_object('revision',idx-1,'state',state));assert (s->>'revision')::int=idx;n:=n+1;
 end loop;
 assert (select sum(stars) from aa_league.points where member_id=m1)=35;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u5,'role','authenticated','is_anonymous',false)::text,true);
 begin perform public.aa_league('snapshot');raise exception 'permanent role accepted';exception when insufficient_privilege then n:=n+1;end;
 assert not has_table_privilege('authenticated','aa_league.members','select');assert not has_table_privilege('authenticated','aa_league.points','insert');assert not has_function_privilege('anon','public.aa_league(text,jsonb)','execute');assert not has_function_privilege('authenticated','aa_league.receipt(uuid,jsonb)','execute');n:=n+4;
 raise notice 'Passed % checks',n;
end $test$;
select 'Mästarligan SQL tests passed' as result;
rollback;
