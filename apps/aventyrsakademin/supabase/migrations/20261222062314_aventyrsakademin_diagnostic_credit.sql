begin;

-- Catalog: distributable app content, not child data. A revision is immutable.
create table aa_private.aa_diagnostic_checkpoints (
 revision text not null,
 subject text not null,
 grade smallint not null check (grade in (3,5,6)),
 checkpoint_id text not null,
 level_number smallint not null check (level_number>0),
 primary key(revision,subject,grade,checkpoint_id)
);
create table aa_private.aa_question_catalog (
 revision text not null,
 subject text not null,
 grade smallint not null check (grade in (3,5,6)),
 question_id text not null,
 text_key text not null,
 answer text not null,
 options text[] not null check (cardinality(options)=4 and answer=any(options)),
 primary key(revision,subject,grade,question_id)
);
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
create index aa_diag_results_catalog_fk on aa_private.aa_diagnostic_results(revision,subject,grade,checkpoint_id);
alter table aa_private.aa_diagnostic_checkpoints enable row level security;
alter table aa_private.aa_question_catalog enable row level security;
alter table aa_private.aa_diagnostic_results enable row level security;
revoke all on aa_private.aa_diagnostic_checkpoints,aa_private.aa_question_catalog,aa_private.aa_diagnostic_results from public,anon,authenticated;

alter table aa_private.aa_star_transactions drop constraint aa_star_transactions_kind_check;
alter table aa_private.aa_star_transactions add constraint aa_star_transactions_kind_check
 check (kind in ('opening','parent_credit','reserve','approve','reject','diagnostic_credit'));
alter table aa_private.aa_star_transactions add column diagnostic_result_id uuid;
alter table aa_private.aa_star_transactions add constraint aa_star_transactions_diagnostic_link
 check ((kind='diagnostic_credit') = (diagnostic_result_id is not null) and (kind<>'diagnostic_credit' or amount=5));
alter table aa_private.aa_star_transactions add constraint aa_star_transactions_diagnostic_fk
 foreign key(profile_id,diagnostic_result_id) references aa_private.aa_diagnostic_results(profile_id,id) on delete restrict;
create unique index aa_diagnostic_once on aa_private.aa_star_transactions(diagnostic_result_id) where diagnostic_result_id is not null;
create index aa_ledger_diag_fk on aa_private.aa_star_transactions(profile_id,diagnostic_result_id) where diagnostic_result_id is not null;
alter table aa_private.aa_star_transactions alter column earned_delta set expression as
 (case when kind in ('opening','parent_credit','diagnostic_credit') then amount else 0 end);
alter table aa_private.aa_star_transactions alter column available_delta set expression as
 (case when kind in ('opening','parent_credit','diagnostic_credit','reject') then amount when kind='reserve' then -amount else 0 end);

-- The parent chose zero starting balance, and only fixed diagnosis credits.
revoke execute on function public.aa_opening_balance(uuid,integer),public.aa_parent_credit(uuid,integer,uuid) from authenticated;
revoke execute on function aa_private.aa_opening_balance(uuid,integer),aa_private.aa_parent_credit(uuid,integer,uuid) from authenticated;

-- Validate the actual source question IDs and chosen answers, not client-reported score.
-- The client is still public, so this is not cryptographic proof of learning.
-- Each valid checkpoint pays exactly five stars once across all devices/revisions.
create function aa_private.aa_claim_diagnostic(p_revision text,p_subject text,p_checkpoint text,p_answers jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p uuid; g smallint; item jsonb; q aa_private.aa_question_catalog%rowtype;
 seen text[]:=array[]::text[]; num_right int:=0; result_id uuid; prior_correct smallint;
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
  if not found or q.text_key=any(seen) or not (item->>'selected'=any(q.options)) then
   raise exception 'Invalid or duplicate question/answer' using errcode='22023';
  end if;
  seen:=array_append(seen,q.text_key);
  if item->>'selected'=q.answer then num_right:=num_right+1;end if;
 end loop;
 if num_right<4 then return jsonb_build_object('status','not_passed','correct',num_right,'stars',0);end if;
 insert into aa_private.aa_diagnostic_results(profile_id,revision,subject,grade,checkpoint_id,correct)
 values(p,p_revision,p_subject,g,p_checkpoint,num_right) returning id into result_id;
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
commit;