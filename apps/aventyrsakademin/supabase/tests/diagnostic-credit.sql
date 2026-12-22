begin;
do $test$
declare
 par uuid:=gen_random_uuid(); kid uuid:=gen_random_uuid(); sib uuid:=gen_random_uuid(); ps uuid:=gen_random_uuid();ks uuid:=gen_random_uuid();ss uuid:=gen_random_uuid();
 f uuid;p uuid;p2 uuid;invite uuid;inv2 uuid;cp1 text;cp2 text;cp3 text;a jsonb;a2 jsonb;a4 jsonb;a3 jsonb; dup jsonb;wrong_grade jsonb;bad_option jsonb;snap jsonb;res jsonb;rw uuid;req uuid;
 denied boolean;n int:=0;
begin
 select checkpoint_id into cp1 from aa_private.aa_diagnostic_checkpoints where revision='2.36' and subject='fysik' and grade=3 order by level_number limit 1;
 select checkpoint_id into cp2 from aa_private.aa_diagnostic_checkpoints where revision='2.36' and subject='fysik' and grade=3 order by level_number offset 1 limit 1;
 select checkpoint_id into cp3 from aa_private.aa_diagnostic_checkpoints where revision='2.36' and subject='biologi' and grade=3 order by level_number limit 1;
 with picked as (select distinct on(text_key) question_id,text_key,answer,options from aa_private.aa_question_catalog where revision='2.36' and subject='fysik' and grade=3 and question_id in (select question_id from aa_private.aa_checkpoint_question_rules where revision='2.36' and subject='fysik' and grade=3 and checkpoint_id=cp1) order by text_key,question_id limit 5),
 numbered as (select *,row_number() over(order by text_key) rn from picked)
 select jsonb_agg(jsonb_build_object('id',question_id,'selected',answer) order by rn),
 jsonb_agg(jsonb_build_object('id',question_id,'selected',case when rn=1 then (select opt from unnest(options) opt where opt<>answer limit 1) else answer end) order by rn),
 jsonb_agg(jsonb_build_object('id',question_id,'selected',case when rn<=2 then (select opt from unnest(options) opt where opt<>answer limit 1) else answer end) order by rn)
 into a,a4,a3 from numbered;
 select jsonb_agg(jsonb_build_object('id',question_id,'selected',answer) order by question_id) into a2 from
 (select distinct on(text_key) question_id,text_key,answer from aa_private.aa_question_catalog where revision='2.36' and subject='fysik' and grade=3 and question_id in (select question_id from aa_private.aa_checkpoint_question_rules where revision='2.36' and subject='fysik' and grade=3 and checkpoint_id=cp2) order by text_key,question_id limit 5) t;
 dup:=jsonb_set(a,'{1}',a->0);bad_option:=jsonb_set(a,'{0,selected}',to_jsonb('NO_SUCH_OPTION'::text));
 select jsonb_agg(jsonb_build_object('id',question_id,'selected',answer) order by question_id) into wrong_grade from
 (select distinct on(text_key) question_id,text_key,answer from aa_private.aa_question_catalog where revision='2.36' and subject='fysik' and grade=6 order by text_key,question_id limit 5) t;
 if cp1 is null or cp2 is null or jsonb_array_length(a)<>5 then raise exception 'Missing catalog seed';end if;n:=n+1;
 insert into auth.users(id,is_anonymous) values(par,false),(kid,true),(sib,true);
 insert into auth.sessions(id,user_id) values(ps,par),(ks,kid),(ss,sib);
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',par,'session_id',ps,'is_anonymous',false,'role','authenticated')::text,true);
 f:=public.aa_create_family();snap:=public.aa_wallet_snapshot();p:=(snap->'profiles'->0->>'id')::uuid;p2:=(snap->'profiles'->1->>'id')::uuid;
 if (snap->'profiles'->0->>'available')::int<>0 then raise exception 'Nonzero start';end if;n:=n+1;
 denied:=false;begin perform public.aa_parent_credit(p,100,gen_random_uuid());exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Manual credit still exposed';end if;n:=n+1;
 denied:=false;begin perform public.aa_opening_balance(p,100);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Opening balance still exposed';end if;n:=n+1;
 invite:=(public.aa_new_pairing(p)->>'code')::uuid;inv2:=(public.aa_new_pairing(p2)->>'code')::uuid;rw:=public.aa_set_reward(null,'Testbelöning',4,true);
 denied:=false;begin perform public.aa_claim_diagnostic('2.36','fysik',cp1,a);exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Parent impersonates child';end if;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',kid,'session_id',ks,'is_anonymous',true,'role','authenticated')::text,true);
 perform public.aa_pair_device(invite);
 res:=public.aa_claim_diagnostic('2.36','fysik',cp1,a3);if res->>'status'<>'not_passed' or (res->>'stars')::int<>0 or (res->>'correct')::int<>3 then raise exception '3/5 wrongly paid: %',res;end if;n:=n+1;
 denied:=false;begin perform public.aa_claim_diagnostic('2.36','fysik',cp1,dup);exception when invalid_parameter_value then denied:=true;end;if not denied then raise exception 'Duplicate question accepted';end if;n:=n+1;
 denied:=false;begin perform public.aa_claim_diagnostic('2.36','fysik',cp1,wrong_grade);exception when invalid_parameter_value then denied:=true;end;if not denied then raise exception 'Wrong grade accepted';end if;n:=n+1;
 denied:=false;begin perform public.aa_claim_diagnostic('2.36','fysik',cp1,bad_option);exception when invalid_parameter_value then denied:=true;end;if not denied then raise exception 'Fake option accepted';end if;n:=n+1;
 denied:=false;begin perform public.aa_claim_diagnostic('2.36','fysik','not-a-checkpoint',a);exception when invalid_parameter_value then denied:=true;end;if not denied then raise exception 'Fake checkpoint allowed';end if;n:=n+1;
 denied:=false;begin perform public.aa_claim_diagnostic('2.36','fysik',cp1,a-4);exception when invalid_parameter_value then denied:=true;end;if not denied then raise exception 'Four answers accepted';end if;n:=n+1;
 res:=public.aa_claim_diagnostic('2.36','fysik',cp1,a4);if res->>'status'<>'credited' or (res->>'stars')::int<>5 or (res->>'correct')::int<>4 then raise exception '4/5 not credited: %',res;end if;n:=n+1;
 res:=public.aa_claim_diagnostic('2.36','fysik',cp1,a);if res->>'status'<>'already_credited' or (res->>'stars')::int<>0 then raise exception 'Repeated checkpoint paid';end if;n:=n+1;
 denied:=false;begin perform public.aa_claim_diagnostic('2.36','fysik',cp2,a);exception when invalid_parameter_value then denied:=true;end;if not denied then raise exception 'Reused receipt paid at distinct checkpoint';end if;n:=n+1;
 res:=public.aa_claim_diagnostic('2.36','fysik',cp2,a2);if res->>'status'<>'credited' or (res->>'stars')::int<>5 then raise exception 'Second checkpoint not credited';end if;n:=n+1;
 denied:=false;begin execute 'select * from aa_private.aa_question_catalog';exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Direct catalog access';end if;n:=n+1;
 snap:=public.aa_wallet_snapshot();if (snap->'profiles'->0->>'available')::int<>10 or (snap->'profiles'->0->>'earned')::int<>10 then raise exception 'Incorrect wallet credit';end if;n:=n+1;
 req:=public.aa_request_reward(rw,gen_random_uuid());
 snap:=public.aa_wallet_snapshot();if (snap->'profiles'->0->>'available')::int<>6 or (snap->'profiles'->0->>'reserved')::int<>4 then raise exception 'Credit could not reserve';end if;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',sib,'session_id',ss,'is_anonymous',true,'role','authenticated')::text,true);
 perform public.aa_pair_device(inv2);snap:=public.aa_wallet_snapshot();
 if (snap->'profiles'->0->>'available')::int<>0 then raise exception 'Sibling balance copied';end if;n:=n+1;
 denied:=false;begin perform public.aa_claim_diagnostic('2.36','fysik',cp1,a);exception when invalid_parameter_value then denied:=true;end;if not denied then raise exception 'Sibling grade checkpoint accepted';end if;n:=n+1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',par,'session_id',ps,'is_anonymous',false,'role','authenticated')::text,true);
 perform public.aa_decide_reward(req,true);snap:=public.aa_wallet_snapshot();
 if (snap->'profiles'->0->>'spent')::int<>4 or (snap->'profiles'->0->>'earned')::int<>10 or (snap->'profiles'->0->>'available')::int<>6 then raise exception 'Spending changed earned stars';end if;n:=n+1;
 reset role;perform set_config('aa.diag_test_count',n::text,true);
end $test$;
select current_setting('aa.diag_test_count')::int as passed_scenarios;
rollback;