-- Isolated test family for an existing parent, no additional project or account.
begin;
alter table aa_private.aa_families add column test_mode boolean not null default false;
alter table aa_private.aa_families drop constraint aa_families_owner_id_key;
alter table aa_private.aa_families add constraint aa_families_owner_scope_key unique(owner_id,test_mode);

create function aa_private.aa_parent_family_scoped(p_test boolean) returns uuid
language plpgsql stable security definer set search_path='' as $$
declare f uuid;
begin
 if p_test is null or not aa_private.aa_session_active() or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
  raise exception 'Parent authentication required' using errcode='42501';
 end if;
 select id into f from aa_private.aa_families where owner_id=auth.uid() and test_mode=p_test;
 if f is null then raise exception 'Family not found' using errcode='42501';end if;
 return f;
end $$;
revoke all on function aa_private.aa_parent_family_scoped(boolean) from public,anon,authenticated;

create or replace function aa_private.aa_parent_family() returns uuid
language sql stable security definer set search_path='' as $$
 select aa_private.aa_parent_family_scoped(false)
$$;


create or replace function aa_private.aa_create_family() returns uuid
language plpgsql security definer set search_path='' as $$
declare f uuid;
begin
  if not aa_private.aa_session_active() or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'Permanent parent account required' using errcode='42501';
  end if;
  insert into aa_private.aa_families(owner_id,test_mode) values(auth.uid(),false)
  on conflict(owner_id,test_mode) do update set owner_id=excluded.owner_id returning id into f;
  insert into aa_private.aa_profiles(family_id,local_key,grade,label)
  values(f,'9',3,'Äventyraren'),(f,'11',5,'Upptäckaren'),(f,'12',6,'Forskaren')
  on conflict(family_id,local_key) do nothing;
  return f;
end $$;

create function aa_private.aa_new_pairing_scoped(p_profile uuid,p_test boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare f uuid; c uuid; expires timestamptz;
begin
  f:=aa_private.aa_parent_family_scoped(p_test);
  perform 1 from aa_private.aa_profiles where id=p_profile and family_id=f for no key update;
  if not found then raise exception 'Profile not owned' using errcode='42501'; end if;
  update aa_private.aa_pairings set cancelled_at=now() where profile_id=p_profile and redeemed_at is null and cancelled_at is null;
  insert into aa_private.aa_pairings(profile_id) values(p_profile) returning code,expires_at into c,expires;
  return jsonb_build_object('code',c,'expires_at',expires);
end $$;

revoke all on function aa_private.aa_new_pairing_scoped(uuid,boolean) from public,anon,authenticated;

create or replace function aa_private.aa_new_pairing(p_profile uuid) returns jsonb
language sql security definer set search_path='' as $$
 select aa_private.aa_new_pairing_scoped(p_profile,false)
$$;

create function aa_private.aa_set_reward_scoped(p_user_reward uuid,p_title text,p_price integer,p_active boolean,p_test boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare f uuid; r uuid;
begin
  f:=aa_private.aa_parent_family_scoped(p_test);
  if p_user_reward is null then
    insert into aa_private.aa_rewards(family_id,title,price,active) values(f,btrim(p_title),p_price,p_active) returning id into r;
  else
    update aa_private.aa_rewards set title=btrim(p_title),price=p_price,active=p_active
    where id=p_user_reward and family_id=f returning id into r;
    if r is null then raise exception 'Reward not owned' using errcode='42501'; end if;
  end if;
  return r;
end $$;

revoke all on function aa_private.aa_set_reward_scoped(uuid,text,integer,boolean,boolean) from public,anon,authenticated;

create or replace function aa_private.aa_set_reward(p_user_reward uuid,p_title text,p_price integer,p_active boolean default true) returns uuid
language sql security definer set search_path='' as $$
 select aa_private.aa_set_reward_scoped(p_user_reward,p_title,p_price,p_active,false)
$$;

create function aa_private.aa_decide_reward_scoped(p_request uuid,p_approve boolean,p_test boolean) returns text
language plpgsql security definer set search_path='' as $$
declare f uuid; req aa_private.aa_reward_requests%rowtype; p uuid; next_status text;
begin
  f:=aa_private.aa_parent_family_scoped(p_test);
  if p_approve is null then raise exception 'Missing decision'; end if;
  next_status:=case when p_approve then 'approved' else 'rejected' end;
  select r.profile_id into p from aa_private.aa_reward_requests r join aa_private.aa_profiles pr on pr.id=r.profile_id
    where r.id=p_request and pr.family_id=f;
  if p is null then raise exception 'Request not owned' using errcode='42501'; end if;
  perform 1 from aa_private.aa_profiles where id=p for no key update;
  select * into req from aa_private.aa_reward_requests where id=p_request for update;
  if req.status=next_status then return req.status; end if;
  if req.status<>'pending' then raise exception 'Request already decided'; end if;
  update aa_private.aa_reward_requests set status=next_status,decided_at=now() where id=p_request;
  insert into aa_private.aa_star_transactions(profile_id,kind,amount,request_id)
  values(p,case when p_approve then 'approve' else 'reject' end,req.price,req.id);
  return next_status;
end $$;

revoke all on function aa_private.aa_decide_reward_scoped(uuid,boolean,boolean) from public,anon,authenticated;

create or replace function aa_private.aa_decide_reward(p_request uuid,p_approve boolean) returns text
language sql security definer set search_path='' as $$
 select aa_private.aa_decide_reward_scoped(p_request,p_approve,false)
$$;

create function aa_private.aa_wallet_snapshot_scoped(p_test boolean) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare f uuid; only_profile uuid; parent_mode boolean;
begin
  if not aa_private.aa_session_active() then raise exception 'Authentication required' using errcode='42501'; end if;
  parent_mode:=not coalesce((auth.jwt()->>'is_anonymous')::boolean,false);
  if parent_mode then f:=aa_private.aa_parent_family_scoped(p_test);
  else
    only_profile:=aa_private.aa_paired_profile();
    select family_id into f from aa_private.aa_profiles where id=only_profile;
  end if;
  if not exists(select 1 from aa_private.aa_families where id=f and test_mode=p_test) then raise exception 'Wrong wallet scope' using errcode='42501';end if;
  return jsonb_build_object(
    'test_mode',p_test,
    'role',case when parent_mode then 'parent' else 'child' end,
    'profiles',coalesce((
      select jsonb_agg(jsonb_build_object('id',p.id,'local_key',p.local_key,'grade',p.grade,'label',p.label,
        'earned',a.earned,'available',a.available,'reserved',a.reserved,'spent',a.spent,'opening_recorded',a.opening_recorded) order by p.local_key::int)
      from aa_private.aa_profiles p
      cross join lateral (select coalesce(sum(earned_delta),0) earned,coalesce(sum(available_delta),0) available,
        coalesce(sum(reserved_delta),0) reserved,coalesce(sum(spent_delta),0) spent,
        coalesce(bool_or(kind='opening'),false) opening_recorded from aa_private.aa_star_transactions where profile_id=p.id) a
      where p.family_id=f and (parent_mode or p.id=only_profile)), '[]'::jsonb),
    'rewards',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'title',r.title,'price',r.price,'active',r.active) order by r.created_at)
      from aa_private.aa_rewards r where r.family_id=f and (parent_mode or r.active)),'[]'::jsonb),
    'requests',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'profile_id',r.profile_id,'title',r.reward_title,'price',r.price,'status',r.status,'created_at',r.created_at,'decided_at',r.decided_at) order by r.created_at desc)
      from aa_private.aa_reward_requests r join aa_private.aa_profiles p on p.id=r.profile_id
      where p.family_id=f and (parent_mode or p.id=only_profile)),'[]'::jsonb),
    'devices',case when parent_mode then coalesce((select jsonb_agg(jsonb_build_object('id',d.user_id,'profile_id',d.profile_id,'created_at',d.created_at,'revoked_at',d.revoked_at))
      from aa_private.aa_devices d join aa_private.aa_profiles p on p.id=d.profile_id where p.family_id=f),'[]'::jsonb) else '[]'::jsonb end
  );
end $$;

revoke all on function aa_private.aa_wallet_snapshot_scoped(boolean) from public,anon,authenticated;

create or replace function aa_private.aa_wallet_snapshot() returns jsonb
language sql stable security definer set search_path='' as $$
 select aa_private.aa_wallet_snapshot_scoped(false)
$$;

create function aa_private.aa_revoke_device_scoped(p_device uuid,p_test boolean) returns void
language plpgsql security definer set search_path='' as $$
declare f uuid; p uuid;
begin
  f:=aa_private.aa_parent_family_scoped(p_test);
  select d.profile_id into p from aa_private.aa_devices d join aa_private.aa_profiles pr on pr.id=d.profile_id where d.user_id=p_device and pr.family_id=f;
  if p is null then raise exception 'Device not owned' using errcode='42501'; end if;
  perform 1 from aa_private.aa_profiles where id=p for no key update;
  update aa_private.aa_devices set revoked_at=coalesce(revoked_at,now()) where user_id=p_device and profile_id=p;
  if not found then raise exception 'Device not owned' using errcode='42501'; end if;
end $$;

revoke all on function aa_private.aa_revoke_device_scoped(uuid,boolean) from public,anon,authenticated;

create or replace function aa_private.aa_revoke_device(p_device uuid) returns void
language sql security definer set search_path='' as $$
 select aa_private.aa_revoke_device_scoped(p_device,false)
$$;


create function aa_private.aa_test_create() returns uuid
language plpgsql security definer set search_path='' as $$
declare f uuid;
begin
 perform aa_private.aa_parent_family_scoped(false);
 insert into aa_private.aa_families(owner_id,test_mode) values(auth.uid(),true)
 on conflict(owner_id,test_mode) do update set owner_id=excluded.owner_id returning id into f;
 insert into aa_private.aa_profiles(family_id,local_key,grade,label)
 values(f,'12',6,'Testaren 20+')
 on conflict(family_id,local_key) do nothing;
 return f;
end $$;

create function aa_private.aa_test_profile() returns uuid
language plpgsql stable security definer set search_path='' as $$
declare p uuid;
begin
 p:=aa_private.aa_paired_profile();
 if not exists(select 1 from aa_private.aa_profiles pr join aa_private.aa_families f on f.id=pr.family_id where pr.id=p and f.test_mode) then
  raise exception 'Test child required' using errcode='42501';
 end if;
 return p;
end $$;
revoke all on function aa_private.aa_test_profile() from public,anon,authenticated;

create function aa_private.aa_test_claim(p_revision text,p_subject text,p_checkpoint text,p_answers jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform aa_private.aa_test_profile();
 return aa_private.aa_claim_diagnostic(p_revision,p_subject,p_checkpoint,p_answers);
end $$;

create function aa_private.aa_test_request(p_reward uuid,p_key uuid) returns uuid
language plpgsql security definer set search_path='' as $$
begin
 perform aa_private.aa_test_profile();
 return aa_private.aa_request_reward(p_reward,p_key);
end $$;

-- Reset only test-wallet rows, under the same per-profile lock used by claims and rewards.
-- No auth users, real family or ordinary local learning history are reset.
create function aa_private.aa_test_reset() returns void
language plpgsql security definer set search_path='' as $$
declare f uuid;
begin
 f:=aa_private.aa_parent_family_scoped(true);
 perform 1 from aa_private.aa_profiles where family_id=f for no key update;
 delete from aa_private.aa_star_transactions t using aa_private.aa_profiles p where t.profile_id=p.id and p.family_id=f;
 delete from aa_private.aa_reward_requests r using aa_private.aa_profiles p where r.profile_id=p.id and p.family_id=f;
 delete from aa_private.aa_diagnostic_results d using aa_private.aa_profiles p where d.profile_id=p.id and p.family_id=f;
 delete from aa_private.aa_rewards where family_id=f;
end $$;


revoke all on function aa_private.aa_test_create() from public,anon,authenticated;
grant execute on function aa_private.aa_test_create() to authenticated;
create function public.aa_test_create() returns uuid
language sql security invoker set search_path='' as $$
 select aa_private.aa_test_create()
$$;
revoke all on function public.aa_test_create() from public,anon,authenticated;
grant execute on function public.aa_test_create() to authenticated;

create function aa_private.aa_test_api_snapshot() returns jsonb
language sql security definer set search_path='' as $$
 select aa_private.aa_wallet_snapshot_scoped(true)
$$;

revoke all on function aa_private.aa_test_api_snapshot() from public,anon,authenticated;
grant execute on function aa_private.aa_test_api_snapshot() to authenticated;
create function public.aa_test_snapshot() returns jsonb
language sql security invoker set search_path='' as $$
 select aa_private.aa_test_api_snapshot()
$$;
revoke all on function public.aa_test_snapshot() from public,anon,authenticated;
grant execute on function public.aa_test_snapshot() to authenticated;

create function aa_private.aa_test_api_new_pairing(p_profile uuid) returns jsonb
language sql security definer set search_path='' as $$
 select aa_private.aa_new_pairing_scoped(p_profile,true)
$$;

revoke all on function aa_private.aa_test_api_new_pairing(uuid) from public,anon,authenticated;
grant execute on function aa_private.aa_test_api_new_pairing(uuid) to authenticated;
create function public.aa_test_new_pairing(p_profile uuid) returns jsonb
language sql security invoker set search_path='' as $$
 select aa_private.aa_test_api_new_pairing(p_profile)
$$;
revoke all on function public.aa_test_new_pairing(uuid) from public,anon,authenticated;
grant execute on function public.aa_test_new_pairing(uuid) to authenticated;

create function aa_private.aa_test_api_revoke(p_device uuid) returns void
language sql security definer set search_path='' as $$
 select aa_private.aa_revoke_device_scoped(p_device,true)
$$;

revoke all on function aa_private.aa_test_api_revoke(uuid) from public,anon,authenticated;
grant execute on function aa_private.aa_test_api_revoke(uuid) to authenticated;
create function public.aa_test_revoke(p_device uuid) returns void
language sql security invoker set search_path='' as $$
 select aa_private.aa_test_api_revoke(p_device)
$$;
revoke all on function public.aa_test_revoke(uuid) from public,anon,authenticated;
grant execute on function public.aa_test_revoke(uuid) to authenticated;

create function aa_private.aa_test_api_set_reward(p_user_reward uuid,p_title text,p_price integer,p_active boolean) returns uuid
language sql security definer set search_path='' as $$
 select aa_private.aa_set_reward_scoped(p_user_reward,p_title,p_price,p_active,true)
$$;

revoke all on function aa_private.aa_test_api_set_reward(uuid,text,integer,boolean) from public,anon,authenticated;
grant execute on function aa_private.aa_test_api_set_reward(uuid,text,integer,boolean) to authenticated;
create function public.aa_test_set_reward(p_user_reward uuid,p_title text,p_price integer,p_active boolean) returns uuid
language sql security invoker set search_path='' as $$
 select aa_private.aa_test_api_set_reward(p_user_reward,p_title,p_price,p_active)
$$;
revoke all on function public.aa_test_set_reward(uuid,text,integer,boolean) from public,anon,authenticated;
grant execute on function public.aa_test_set_reward(uuid,text,integer,boolean) to authenticated;

create function aa_private.aa_test_api_decide(p_request uuid,p_approve boolean) returns text
language sql security definer set search_path='' as $$
 select aa_private.aa_decide_reward_scoped(p_request,p_approve,true)
$$;

revoke all on function aa_private.aa_test_api_decide(uuid,boolean) from public,anon,authenticated;
grant execute on function aa_private.aa_test_api_decide(uuid,boolean) to authenticated;
create function public.aa_test_decide(p_request uuid,p_approve boolean) returns text
language sql security invoker set search_path='' as $$
 select aa_private.aa_test_api_decide(p_request,p_approve)
$$;
revoke all on function public.aa_test_decide(uuid,boolean) from public,anon,authenticated;
grant execute on function public.aa_test_decide(uuid,boolean) to authenticated;

revoke all on function aa_private.aa_test_claim(text,text,text,jsonb) from public,anon,authenticated;
grant execute on function aa_private.aa_test_claim(text,text,text,jsonb) to authenticated;
create function public.aa_test_claim(p_revision text,p_subject text,p_checkpoint text,p_answers jsonb) returns jsonb
language sql security invoker set search_path='' as $$
 select aa_private.aa_test_claim(p_revision,p_subject,p_checkpoint,p_answers)
$$;
revoke all on function public.aa_test_claim(text,text,text,jsonb) from public,anon,authenticated;
grant execute on function public.aa_test_claim(text,text,text,jsonb) to authenticated;

revoke all on function aa_private.aa_test_request(uuid,uuid) from public,anon,authenticated;
grant execute on function aa_private.aa_test_request(uuid,uuid) to authenticated;
create function public.aa_test_request(p_reward uuid,p_key uuid) returns uuid
language sql security invoker set search_path='' as $$
 select aa_private.aa_test_request(p_reward,p_key)
$$;
revoke all on function public.aa_test_request(uuid,uuid) from public,anon,authenticated;
grant execute on function public.aa_test_request(uuid,uuid) to authenticated;

revoke all on function aa_private.aa_test_reset() from public,anon,authenticated;
grant execute on function aa_private.aa_test_reset() to authenticated;
create function public.aa_test_reset() returns void
language sql security invoker set search_path='' as $$
 select aa_private.aa_test_reset()
$$;
revoke all on function public.aa_test_reset() from public,anon,authenticated;
grant execute on function public.aa_test_reset() to authenticated;

commit;
