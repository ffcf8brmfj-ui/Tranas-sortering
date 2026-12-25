-- Included inside the rollback-only child revision CI transaction.
\ir ../../tools/quality-wallet-fixture-259.sql
do $test$
declare g smallint; parent_id uuid:=gen_random_uuid(); family_id uuid:=gen_random_uuid(); child_id uuid; session_id uuid; profile_uuid uuid; c record; old_answers jsonb; new_answers jsonb; bad_answers jsonb; result jsonb; n int:=0; denied boolean;
begin
 insert into auth.users values(parent_id,false);
 insert into aa_private.aa_families(id,owner_id,test_mode) values(family_id,parent_id,false);
 foreach g in array array[3,5,6]::smallint[] loop
  -- Same checkpoint is independently tested on two separate synthetic children, old-first and new-first.
  for rev in 1..2 loop
   child_id:=gen_random_uuid();session_id:=gen_random_uuid();profile_uuid:=gen_random_uuid();
   insert into auth.users values(child_id,true);
   insert into auth.sessions(id,user_id) values(session_id,child_id);
   insert into aa_private.aa_profiles(id,family_id,local_key,grade,label) values(profile_uuid,family_id,g::text||'-'||rev,g,'Synthetic');
   insert into aa_private.aa_devices(user_id,profile_id) values(child_id,profile_uuid);
   for c in select * from aa_private.aa_diagnostic_checkpoints q where q.grade=g and q.revision='2.59' order by q.subject,q.level_number loop
    select jsonb_agg(jsonb_build_object('id',v.question_id,'selected',v.answer) order by v.question_id) into old_answers from (
     select distinct on(q.text_key) q.question_id,q.answer from aa_private.aa_question_catalog q
      join aa_private.aa_checkpoint_question_rules r using(revision,subject,grade,question_id)
      where q.revision='2.36' and q.grade=g and q.subject=c.subject and r.checkpoint_id=c.checkpoint_id order by q.text_key,q.question_id limit 5) v;
    -- Prefer one changed ID so a tampered cross-revision proof cannot pass.
    select jsonb_agg(jsonb_build_object('id',v.question_id,'selected',v.answer) order by v.changed desc,v.question_id) into new_answers from (
      select * from (select distinct on(q.text_key) q.question_id,q.answer,q.question_id like '%-r259' as changed from aa_private.aa_question_catalog q
      join aa_private.aa_checkpoint_question_rules r using(revision,subject,grade,question_id)
      where q.revision='2.59' and q.grade=g and q.subject=c.subject and r.checkpoint_id=c.checkpoint_id order by q.text_key,q.question_id) d order by changed desc,question_id limit 5) v;
    assert jsonb_array_length(old_answers)=5 and jsonb_array_length(new_answers)=5;
    execute 'set local role authenticated';
    perform set_config('request.jwt.claims',jsonb_build_object('sub',child_id,'session_id',session_id,'is_anonymous',true,'role','authenticated')::text,true);
    if rev=1 then
     if new_answers->0->>'id' like '%-r259' then
      denied:=false;begin perform public.aa_claim_diagnostic('2.36',c.subject,c.checkpoint_id,new_answers);exception when invalid_parameter_value then denied:=true;end;assert denied;
     end if;
     result:=public.aa_claim_diagnostic('2.36',c.subject,c.checkpoint_id,old_answers);
     assert result->>'status'='credited' and (result->>'stars')::int=5;
     result:=public.aa_claim_diagnostic('2.59',c.subject,c.checkpoint_id,new_answers);
    else
     result:=public.aa_claim_diagnostic('2.59',c.subject,c.checkpoint_id,new_answers);
     assert result->>'status'='credited' and (result->>'stars')::int=5;
     result:=public.aa_claim_diagnostic('2.36',c.subject,c.checkpoint_id,old_answers);
    end if;
    assert result->>'status'='already_credited' and (result->>'stars')::int=0;
    reset role;n:=n+1;
   end loop;
   assert (select count(*) from aa_private.aa_diagnostic_results r where r.profile_id=profile_uuid)=(select count(*) from aa_private.aa_diagnostic_checkpoints q where q.revision='2.59' and q.grade=g);
  end loop;
 end loop;
 assert n=140;
 assert (select count(*) from aa_private.aa_star_transactions t where t.kind='diagnostic_credit')=140;
 assert (select sum(t.amount) from aa_private.aa_star_transactions t where t.kind='diagnostic_credit')=700;
end $test$;
select 'PASS actual wallet RPC on all 70 revised checkpoints in both revision orders, 140 credits and duplicate protection';
