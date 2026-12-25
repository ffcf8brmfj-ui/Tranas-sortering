create table aa_private.aa_diagnostic_results (
 id uuid primary key default gen_random_uuid(),
 profile_id uuid not null references aa_private.aa_profiles(id) on delete restrict,
 revision text not null,
 subject text not null,
 grade smallint not null check (grade in (3,5,6)),
 checkpoint_id text not null,
 correct smallint not null check (correct between 4 and 5),
 created_at timestamptz not null default now(),
 unique(profile_id,subject,checkpoint_id),
 unique(profile_id,id),
 foreign key(revision,subject,grade,checkpoint_id) references aa_private.aa_diagnostic_checkpoints(revision,subject,grade,checkpoint_id)
);
alter table aa_private.aa_diagnostic_results add column receipt_fingerprint text not null;
create unique index aa_receipt_fingerprint_once on aa_private.aa_diagnostic_results(profile_id,receipt_fingerprint);
-- Ledger scaffold only; no real user balances.
alter table aa_private.aa_star_transactions add column profile_id uuid references aa_private.aa_profiles(id),
 add column kind text, add column amount integer, add column diagnostic_result_id uuid references aa_private.aa_diagnostic_results(id);
create unique index quality_wallet_once on aa_private.aa_star_transactions(diagnostic_result_id) where diagnostic_result_id is not null;

create function aa_private.aa_paired_profile() returns uuid
language plpgsql stable security definer set search_path='' as $$
declare p uuid;
begin
  if not aa_private.aa_session_active() or not coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then raise exception 'Child authentication required' using errcode='42501'; end if;
  select profile_id into p from aa_private.aa_devices where user_id=auth.uid() and revoked_at is null;
  if p is null then raise exception 'Device not paired' using errcode='42501'; end if;
  return p;
end $$;
create or replace function aa_private.aa_claim_diagnostic(p_revision text,p_subject text,p_checkpoint text,p_answers jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p uuid; g smallint; item jsonb; q aa_private.aa_question_catalog%rowtype;
 seen text[]:=array[]::text[]; num_right int:=0; result_id uuid; prior_correct smallint; fingerprint text;
begin
 p:=aa_private.aa_paired_profile();
 select grade into g from aa_private.aa_profiles where id=p for no key update;
 perform 1 from aa_private.aa_devices where user_id=auth.uid() and profile_id=p and revoked_at is null for share;
 if not found then raise exception 'Device not paired' using errcode='42501';end if;
 select id,correct into result_id,prior_correct from aa_private.aa_diagnostic_results
  where profile_id=p and subject=p_subject and checkpoint_id=p_checkpoint;
 if found then return jsonb_build_object('status','already_credited','correct',prior_correct,'stars',0,'result_id',result_id);end if;
 perform 1 from aa_private.aa_diagnostic_checkpoints where revision=p_revision and subject=p_subject and grade=g and checkpoint_id=p_checkpoint;
 if not found then raise exception 'Invalid checkpoint' using errcode='22023';end if;
 if jsonb_typeof(p_answers) is distinct from 'array' or jsonb_array_length(p_answers)<>5 then
  raise exception 'Five answers required' using errcode='22023';
 end if;
 for item in select value from jsonb_array_elements(p_answers) loop
  if jsonb_typeof(item) is distinct from 'object' or jsonb_typeof(item->'id') is distinct from 'string' or jsonb_typeof(item->'selected') is distinct from 'string' then
   raise exception 'Invalid answer format' using errcode='22023';
  end if;
  select * into q from aa_private.aa_question_catalog where revision=p_revision and subject=p_subject and grade=g and question_id=item->>'id';
  if not found or q.text_key=any(seen) or not (item->>'selected'=any(q.options)) or not exists(
   select 1 from aa_private.aa_checkpoint_question_rules r where r.revision=p_revision and r.subject=p_subject and r.grade=g and r.checkpoint_id=p_checkpoint and r.question_id=q.question_id
  ) then
   raise exception 'Invalid or duplicate question/answer' using errcode='22023';
  end if;
  seen:=array_append(seen,q.text_key);
  if item->>'selected'=q.answer then num_right:=num_right+1;end if;
 end loop;
 if num_right<4 then return jsonb_build_object('status','not_passed','correct',num_right,'stars',0);end if;
 fingerprint:=md5(array_to_string(array(select unnest(seen) order by 1),chr(31)));
 if exists(select 1 from aa_private.aa_diagnostic_results where profile_id=p and receipt_fingerprint=fingerprint) then
  raise exception 'Diagnostic question set already redeemed' using errcode='22023';
 end if;
 insert into aa_private.aa_diagnostic_results(profile_id,revision,subject,grade,checkpoint_id,correct,receipt_fingerprint)
 values(p,p_revision,p_subject,g,p_checkpoint,num_right,fingerprint) returning id into result_id;
 insert into aa_private.aa_star_transactions(profile_id,kind,amount,diagnostic_result_id)
 values(p,'diagnostic_credit',5,result_id);
 return jsonb_build_object('status','credited','correct',num_right,'stars',5,'result_id',result_id);
end $$;
revoke all on function aa_private.aa_claim_diagnostic(text,text,text,jsonb) from public,anon,authenticated;
grant execute on function aa_private.aa_claim_diagnostic(text,text,text,jsonb) to authenticated;
create function public.aa_claim_diagnostic(p_revision text,p_subject text,p_checkpoint text,p_answers jsonb) returns jsonb
language sql security invoker set search_path='' as $$
 select aa_private.aa_claim_diagnostic(p_revision,p_subject,p_checkpoint,p_answers);
$$;
revoke all on function public.aa_claim_diagnostic(text,text,text,jsonb) from public,anon,authenticated;
grant execute on function public.aa_claim_diagnostic(text,text,text,jsonb) to authenticated;
revoke all on function aa_private.aa_paired_profile() from public,anon,authenticated;
