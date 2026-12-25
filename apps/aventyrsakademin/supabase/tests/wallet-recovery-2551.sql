-- Synthetic family and devices, no lasting writes. Run only as database owner.
begin;
do $test$
declare
 par uuid:=gen_random_uuid(); ps uuid:=gen_random_uuid(); kid uuid; ks uuid;
 t record; cp record; g int; p uuid; inv uuid; device uuid; paired timestamptz;
 snap jsonb; proof jsonb; failproof jsonb; res jsonb; n int:=0; earned int; total int:=0; denied boolean;
 expect_pairing_time boolean:=position('paired_at' in pg_get_functiondef('aa_private.aa_wallet_snapshot()'::regprocedure))>0;
begin
 insert into auth.users(id,is_anonymous) values(par,false);
 insert into auth.sessions(id,user_id) values(ps,par);
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',par,'session_id',ps,'is_anonymous',false,'role','authenticated')::text,true);
 perform public.aa_create_family();snap:=public.aa_wallet_snapshot();
 if snap ? 'paired_at' then raise exception 'Parent received child device time';end if;
 for g in select unnest(array[3,5,6]) loop
  reset role;
  kid:=gen_random_uuid();ks:=gen_random_uuid();
  insert into auth.users(id,is_anonymous) values(kid,true);
  insert into auth.sessions(id,user_id) values(ks,kid);
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims',jsonb_build_object('sub',par,'session_id',ps,'is_anonymous',false,'role','authenticated')::text,true);
  snap:=public.aa_wallet_snapshot();
  select (x->>'id')::uuid into p from jsonb_array_elements(snap->'profiles') x where (x->>'grade')::int=g;
  inv:=(public.aa_new_pairing(p)->>'code')::uuid;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',kid,'session_id',ks,'is_anonymous',true,'role','authenticated')::text,true);
  denied:=false;begin perform public.aa_wallet_snapshot();exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Unpaired snapshot accepted';end if;
  perform public.aa_pair_device(inv);
  snap:=public.aa_wallet_snapshot();
  reset role;
  select user_id,created_at into device,paired from aa_private.aa_devices where user_id=kid and profile_id=p and revoked_at is null;
  if expect_pairing_time and ((snap->>'paired_at')::timestamptz is distinct from paired or snap->'devices'<>'[]'::jsonb) then raise exception 'Wrong pairing time or exposed devices';end if;
  earned:=0;
  for cp in select distinct on (subject,checkpoint_id) revision,subject,checkpoint_id from aa_private.aa_diagnostic_checkpoints where grade=g order by subject,checkpoint_id,revision desc loop
   -- All real checkpoint rules; choose five distinct text keys, four correct and one wrong.
   select jsonb_agg(jsonb_build_object('id',question_id,'selected',case when rn=5 then (select opt from unnest(options) opt where opt<>answer limit 1) else answer end) order by rn),
          jsonb_agg(jsonb_build_object('id',question_id,'selected',case when rn>=4 then (select opt from unnest(options) opt where opt<>answer limit 1) else answer end) order by rn)
    into proof,failproof
    from (select z.*,row_number() over(order by md5(z.question_id||cp.checkpoint_id)) rn from
      (select distinct on(q.text_key) q.* from aa_private.aa_question_catalog q
       join aa_private.aa_checkpoint_question_rules r using(revision,subject,grade,question_id)
       where q.revision=cp.revision and q.subject=cp.subject and q.grade=g and r.checkpoint_id=cp.checkpoint_id
       order by q.text_key,q.question_id) z order by rn limit 5) v;
   if jsonb_array_length(proof) is distinct from 5 then raise exception 'Incomplete fixture % %',g,cp;end if;
   execute 'set local role authenticated';
   res:=public.aa_claim_diagnostic(cp.revision,cp.subject,cp.checkpoint_id,failproof);
   if res->>'status'<>'not_passed' or (res->>'stars')::int<>0 then raise exception '3/5 was rewarded % %',cp,res;end if;n:=n+1;
   res:=public.aa_claim_diagnostic(cp.revision,cp.subject,cp.checkpoint_id,proof);
   if res->>'status'<>'credited' or (res->>'correct')::int<>4 or (res->>'stars')::int<>5 then raise exception '4/5 failed % %',cp,res;end if;n:=n+1;
   res:=public.aa_claim_diagnostic(cp.revision,cp.subject,cp.checkpoint_id,proof);
   if res->>'status'<>'already_credited' or (res->>'stars')::int<>0 then raise exception 'Duplicate credit % %',cp,res;end if;n:=n+1;
   earned:=earned+5;total:=total+1;
   snap:=public.aa_wallet_snapshot();
   if (snap->'profiles'->0->>'available')::int<>earned or (snap->'profiles'->0->>'earned')::int<>earned or jsonb_array_length(snap->'profiles')<>1 then raise exception 'Wrong snapshot balance';end if;n:=n+1;
   reset role;
  end loop;
  if (select count(*) from aa_private.aa_diagnostic_results where profile_id=p)<>earned/5 then raise exception 'Duplicate result rows';end if;
  if (select count(*) from aa_private.aa_star_transactions where profile_id=p and amount=5)<>earned/5 then raise exception 'Duplicate ledger rows';end if;
  execute 'set local role authenticated';
  perform set_config('request.jwt.claims',jsonb_build_object('sub',par,'session_id',ps,'is_anonymous',false,'role','authenticated')::text,true);
  perform public.aa_revoke_device(device);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',kid,'session_id',ks,'is_anonymous',true,'role','authenticated')::text,true);
  denied:=false;begin perform public.aa_wallet_snapshot();exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Revoked snapshot accepted';end if;
  denied:=false;begin perform public.aa_claim_diagnostic('2.36','matte','invalid','[]');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Revoked claim accepted';end if;
  n:=n+4;
 end loop;
 reset role;
 if total<>83 then raise exception 'Expected 83 checkpoints, got %',total;end if;
 perform set_config('aa.wallet_test_count',n::text,true);
 perform set_config('aa.wallet_pairing_time_tested',expect_pairing_time::text,true);
end $test$;
select current_setting('aa.wallet_test_count')::int as passed_scenarios, current_setting('aa.wallet_pairing_time_tested')::boolean as pairing_time_tested;
rollback;
