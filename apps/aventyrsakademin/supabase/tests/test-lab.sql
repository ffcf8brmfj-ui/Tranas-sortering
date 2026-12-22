begin;
do $test$
declare
 parent uuid:=gen_random_uuid();other_parent uuid:=gen_random_uuid();real_child uuid:=gen_random_uuid();test_child uuid:=gen_random_uuid();
 ps uuid:=gen_random_uuid();ops uuid:=gen_random_uuid();rs uuid:=gen_random_uuid();ts uuid:=gen_random_uuid();
 real_f uuid;test_f uuid;real_p uuid;test_p uuid;real_code uuid;test_code uuid;real_reward uuid;test_reward uuid;test_reward2 uuid;
 rq uuid;rq2 uuid;cp text;ans jsonb;bad jsonb;snap jsonb;result jsonb;denied boolean;n int:=0;
begin
 select checkpoint_id into cp from aa_private.aa_diagnostic_checkpoints where revision='2.36' and subject='fysik' and grade=6 order by level_number limit 1;
 select jsonb_agg(jsonb_build_object('id',question_id,'selected',answer) order by text_key) into ans from
 (select distinct on(q.text_key) q.question_id,q.text_key,q.answer from aa_private.aa_question_catalog q
 join aa_private.aa_checkpoint_question_rules r using(revision,subject,grade,question_id)
 where q.revision='2.36' and q.subject='fysik' and q.grade=6 and r.checkpoint_id=cp order by q.text_key,q.question_id limit 5) z;
 if jsonb_array_length(ans)<>5 then raise exception 'Missing sample';end if;
 select jsonb_agg(jsonb_build_object('id',item->>'id','selected', (select opt from unnest(q.options) opt where opt<>q.answer limit 1))) into bad
 from jsonb_array_elements(ans) item join aa_private.aa_question_catalog q on q.question_id=item->>'id' and q.revision='2.36' and q.subject='fysik' and q.grade=6;
 insert into auth.users(id,is_anonymous) values(parent,false),(other_parent,false),(real_child,true),(test_child,true);
 insert into auth.sessions(id,user_id) values(ps,parent),(ops,other_parent),(rs,real_child),(ts,test_child);
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',parent,'session_id',ps,'is_anonymous',false,'role','authenticated')::text,true);
 real_f:=public.aa_create_family();test_f:=public.aa_test_create();
 if real_f=test_f or public.aa_test_create()<>test_f or public.aa_create_family()<>real_f then raise exception 'Scope/idempotence';end if;n:=n+1;
 snap:=public.aa_wallet_snapshot();if snap->>'test_mode'<>'false' or jsonb_array_length(snap->'profiles')<>3 then raise exception 'Real snapshot wrong';end if;real_p:=(snap->'profiles'->2->>'id')::uuid;n:=n+1;
 snap:=public.aa_test_snapshot();if snap->>'test_mode'<>'true' or jsonb_array_length(snap->'profiles')<>1 or (snap->'profiles'->0->>'available')::int<>0 then raise exception 'Test snapshot wrong';end if;test_p:=(snap->'profiles'->0->>'id')::uuid;n:=n+1;
 if test_p=real_p then raise exception 'Same profile';end if;n:=n+1;
 denied:=false;begin perform public.aa_test_new_pairing(real_p);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Test pairing escaped';end if;n:=n+1;
 denied:=false;begin perform public.aa_new_pairing(test_p);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Real pairing escaped';end if;n:=n+1;
 real_code:=(public.aa_new_pairing(real_p)->>'code')::uuid;
 test_code:=(public.aa_test_new_pairing(test_p)->>'code')::uuid;
 real_reward:=public.aa_set_reward(null,'Real example',3,true);
 test_reward:=public.aa_test_set_reward(null,'Test example',3,true);
 test_reward2:=public.aa_test_set_reward(null,'Test reject',2,true);
 denied:=false;begin perform public.aa_test_set_reward(real_reward,'Modified',1,true);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Test reward escaped';end if;n:=n+1;
 denied:=false;begin perform public.aa_set_reward(test_reward,'Modified',1,true);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Real reward escaped';end if;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',real_child,'session_id',rs,'is_anonymous',true,'role','authenticated')::text,true);
 perform public.aa_pair_device(real_code);
 denied:=false;begin perform public.aa_test_snapshot();exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Real child test snapshot';end if;n:=n+1;
 denied:=false;begin perform public.aa_test_claim('2.36','fysik',cp,ans);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Real child test credit';end if;n:=n+1;
 denied:=false;begin perform public.aa_test_request(real_reward,gen_random_uuid());exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Real child test request';end if;n:=n+1;
 result:=public.aa_claim_diagnostic('2.36','fysik',cp,ans);if result->>'status'<>'credited' then raise exception 'Real ordinary credit broken';end if;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',test_child,'session_id',ts,'is_anonymous',true,'role','authenticated')::text,true);
 perform public.aa_pair_device(test_code);
 denied:=false;begin perform public.aa_wallet_snapshot();exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Test child real snapshot';end if;n:=n+1;
 denied:=false;begin perform public.aa_test_create();exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Child creates family';end if;n:=n+1;
 denied:=false;begin perform public.aa_test_reset();exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Child reset';end if;n:=n+1;
 result:=public.aa_test_claim('2.36','fysik',cp,bad);if result->>'status'<>'not_passed' then raise exception 'Failed test diagnosis paid';end if;n:=n+1;
 result:=public.aa_test_claim('2.36','fysik',cp,ans);if result->>'status'<>'credited' or (result->>'stars')::int<>5 then raise exception 'Test credit broken';end if;n:=n+1;
 result:=public.aa_test_claim('2.36','fysik',cp,ans);if result->>'status'<>'already_credited' then raise exception 'Test duplicate paid';end if;n:=n+1;
 denied:=false;begin perform public.aa_test_request(real_reward,gen_random_uuid());exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Test child real reward';end if;n:=n+1;
 rq:=public.aa_test_request(test_reward,gen_random_uuid());rq2:=public.aa_test_request(test_reward2,gen_random_uuid());
 snap:=public.aa_test_snapshot();if (snap->'profiles'->0->>'available')::int<>0 or (snap->'profiles'->0->>'reserved')::int<>5 or jsonb_array_length(snap->'requests')<>2 then raise exception 'Test reserves';end if;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',parent,'session_id',ps,'is_anonymous',false,'role','authenticated')::text,true);
 denied:=false;begin perform public.aa_decide_reward(rq,true);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Production approved test request';end if;n:=n+1;
 perform public.aa_test_decide(rq,true);perform public.aa_test_decide(rq2,false);
 snap:=public.aa_test_snapshot();if (snap->'profiles'->0->>'spent')::int<>3 or (snap->'profiles'->0->>'available')::int<>2 or (snap->'profiles'->0->>'reserved')::int<>0 then raise exception 'Test approve/reject';end if;n:=n+1;
 snap:=public.aa_wallet_snapshot();if (snap->'profiles'->2->>'available')::int<>5 or jsonb_array_length(snap->'rewards')<>1 or jsonb_array_length(snap->'requests')<>0 then raise exception 'Real family changed';end if;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',other_parent,'session_id',ops,'is_anonymous',false,'role','authenticated')::text,true);
 denied:=false;begin perform public.aa_test_create();exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Unauthorized test creation';end if;n:=n+1;
 perform public.aa_create_family();perform public.aa_test_create();
 denied:=false;begin perform public.aa_test_new_pairing(test_p);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Other parent got pairing';end if;n:=n+1;
 denied:=false;begin perform public.aa_test_decide(rq,true);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Other parent decided';end if;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',parent,'session_id',ps,'is_anonymous',false,'role','authenticated')::text,true);
 perform public.aa_test_reset();snap:=public.aa_test_snapshot();
 if (snap->'profiles'->0->>'earned')::int<>0 or jsonb_array_length(snap->'requests')<>0 or jsonb_array_length(snap->'rewards')<>0 or jsonb_array_length(snap->'devices')<>1 then raise exception 'Test reset wrong';end if;n:=n+1;
 snap:=public.aa_wallet_snapshot();if (snap->'profiles'->2->>'available')::int<>5 or jsonb_array_length(snap->'rewards')<>1 then raise exception 'Reset affected real wallet';end if;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',test_child,'session_id',ts,'is_anonymous',true,'role','authenticated')::text,true);
 result:=public.aa_test_claim('2.36','fysik',cp,ans);if result->>'status'<>'credited' then raise exception 'Test checkpoint not reusable after reset';end if;n:=n+1;
 if has_function_privilege('authenticated','aa_private.aa_parent_family_scoped(boolean)','EXECUTE') or has_function_privilege('authenticated','aa_private.aa_wallet_snapshot_scoped(boolean)','EXECUTE') or has_function_privilege('anon','public.aa_test_create()','EXECUTE') then raise exception 'Internal scope exposed';end if;n:=n+1;
 reset role;
 perform set_config('aa.lab_test_count',n::text,true);
end $test$;
select current_setting('aa.lab_test_count')::int as passed_scenarios;
rollback;
