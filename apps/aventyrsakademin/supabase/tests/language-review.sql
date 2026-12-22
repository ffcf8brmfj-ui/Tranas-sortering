begin;
do $test$
declare
 par uuid:=gen_random_uuid(); kid uuid:=gen_random_uuid(); kid2 uuid:=gen_random_uuid(); ps uuid:=gen_random_uuid();ks uuid:=gen_random_uuid();ks2 uuid:=gen_random_uuid();
 snap jsonb; p5 uuid;p6 uuid; inv5 uuid;inv6 uuid;
 t record; a_old jsonb; a_new jsonb; a_wrong jsonb; a_next jsonb; res jsonb;denied boolean;n int:=0;
begin
 if (select count(*) from aa_private.aa_question_catalog where revision='2.46')<>473 or (select count(*) from aa_private.aa_checkpoint_question_rules where revision='2.46')<>473 or (select count(*) from aa_private.aa_diagnostic_checkpoints where revision='2.46')<>6 then raise exception 'Missing catalog';end if;n:=n+1;
 if (select count(*) from aa_private.aa_question_catalog where revision='2.36' and subject in ('tyska','franska'))<>471 then raise exception 'Old catalog lost';end if;n:=n+1;
 insert into auth.users(id,is_anonymous) values(par,false),(kid,true),(kid2,true);
 insert into auth.sessions(id,user_id) values(ps,par),(ks,kid),(ks2,kid2);
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',par,'session_id',ps,'is_anonymous',false,'role','authenticated')::text,true);
 perform public.aa_create_family();snap:=public.aa_wallet_snapshot();
 select (x->>'id')::uuid into p5 from jsonb_array_elements(snap->'profiles') x where (x->>'grade')::int=5;
 select (x->>'id')::uuid into p6 from jsonb_array_elements(snap->'profiles') x where (x->>'grade')::int=6;
 inv5:=(public.aa_new_pairing(p5)->>'code')::uuid; inv6:=(public.aa_new_pairing(p6)->>'code')::uuid;
 for t in select * from (values ('tyska',5,kid,ks,inv5),('franska',6,kid2,ks2,inv6)) v(sid,g,uid,sess,invite) loop
 reset role;
 select jsonb_agg(jsonb_build_object('id',question_id,'selected',answer)) into a_old from
 (select distinct on(q.text_key) q.* from aa_private.aa_question_catalog q join aa_private.aa_checkpoint_question_rules r using(revision,subject,grade,question_id)
 where q.revision='2.36' and q.subject=t.sid and q.grade=t.g and r.checkpoint_id=t.sid||'-block-5' order by q.text_key,q.question_id limit 5) z;
 select jsonb_agg(jsonb_build_object('id',question_id,'selected',answer)) into a_new from
 (select distinct on(q.text_key) q.* from aa_private.aa_question_catalog q join aa_private.aa_checkpoint_question_rules r using(revision,subject,grade,question_id)
 where q.revision='2.46' and q.subject=t.sid and q.grade=t.g and r.checkpoint_id=t.sid||'-block-5' and q.question_id like '%-r46' order by q.text_key,q.question_id limit 5) z;
 select jsonb_agg(jsonb_build_object('id',question_id,'selected',answer)) into a_next from
 (select distinct on(q.text_key) q.* from aa_private.aa_question_catalog q join aa_private.aa_checkpoint_question_rules r using(revision,subject,grade,question_id)
 where q.revision='2.46' and q.subject=t.sid and q.grade=t.g and r.checkpoint_id=t.sid||'-block-10' order by q.text_key,q.question_id limit 5) z;
 if jsonb_array_length(a_old)<>5 or jsonb_array_length(a_new)<>5 or jsonb_array_length(a_next)<>5 then raise exception 'Bad test fixtures';end if;
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',t.uid,'session_id',t.sess,'is_anonymous',true,'role','authenticated')::text,true);
 perform public.aa_pair_device(t.invite);
 denied:=false;begin perform public.aa_claim_diagnostic('2.36',t.sid,t.sid||'-block-5',a_new);exception when invalid_parameter_value then denied:=true;end;if not denied then raise exception 'New question accepted by old revision';end if;n:=n+1;
 denied:=false;begin perform public.aa_claim_diagnostic('2.46',t.sid,t.sid||'-block-5',a_next);exception when invalid_parameter_value then denied:=true;end;if not denied then raise exception 'Future checkpoint accepted';end if;n:=n+1;
 res:=public.aa_claim_diagnostic('2.36',t.sid,t.sid||'-block-5',a_old);if res->>'status'<>'credited' or (res->>'stars')::int<>5 then raise exception 'Legacy receipt failed %',res;end if;n:=n+1;
 res:=public.aa_claim_diagnostic('2.46',t.sid,t.sid||'-block-5',a_new);if res->>'status'<>'already_credited' or (res->>'stars')::int<>0 then raise exception 'Duplicate revision payment %',res;end if;n:=n+1;
 res:=public.aa_claim_diagnostic('2.46',t.sid,t.sid||'-block-10',a_next);if res->>'status'<>'credited' or (res->>'stars')::int<>5 then raise exception 'New receipt failed %',res;end if;n:=n+1;
 snap:=public.aa_wallet_snapshot();if (snap->'profiles'->0->>'available')::int<>10 then raise exception 'Wrong balance';end if;n:=n+1;
 end loop;
 reset role;perform set_config('aa.language_test_count',n::text,true);
end $test$;
select current_setting('aa.language_test_count')::int as passed_scenarios;
rollback;
