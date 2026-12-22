-- Äventyrsakademin 2.37: isolated wallet foundation.
-- Not connected to the public learning app.
-- No service/secret key in the browser, no direct wallet table writes.
begin;

create schema aa_private;
revoke all on schema aa_private from public, anon, authenticated;
grant usage on schema aa_private to authenticated;

create table aa_private.aa_families (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);
create table aa_private.aa_profiles (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references aa_private.aa_families(id) on delete restrict,
  local_key text not null check (local_key in ('9','11','12')),
  grade smallint not null check (grade in (3,5,6)),
  label text not null check (char_length(label) between 1 and 60),
  unique (family_id, local_key)
);
create table aa_private.aa_devices (
  user_id uuid primary key references auth.users(id) on delete cascade,
  profile_id uuid not null references aa_private.aa_profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  revoked_at timestamptz
);
create table aa_private.aa_pairings (
  code uuid primary key default gen_random_uuid(),
  profile_id uuid not null references aa_private.aa_profiles(id) on delete restrict,
  expires_at timestamptz not null default (now() + interval '15 minutes'),
  redeemed_by uuid references auth.users(id) on delete set null,
  redeemed_at timestamptz,
  cancelled_at timestamptz
);
create table aa_private.aa_rewards (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references aa_private.aa_families(id) on delete restrict,
  title text not null check (char_length(btrim(title)) between 1 and 80),
  price integer not null check (price between 1 and 1000000),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table aa_private.aa_reward_requests (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references aa_private.aa_profiles(id) on delete restrict,
  reward_id uuid not null references aa_private.aa_rewards(id) on delete restrict,
  client_key uuid not null,
  reward_title text not null,
  price integer not null check (price > 0),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  unique (profile_id,client_key),
  check ((status='pending') = (decided_at is null))
);
create table aa_private.aa_star_transactions (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references aa_private.aa_profiles(id) on delete restrict,
  kind text not null check (kind in ('opening','parent_credit','reserve','approve','reject')),
  amount integer not null check (amount between 0 and 1000000),
  request_id uuid references aa_private.aa_reward_requests(id) on delete restrict,
  client_key uuid,
  created_at timestamptz not null default now(),
  -- The accounting columns are generated, never supplied by a client.
  earned_delta bigint generated always as (case when kind in ('opening','parent_credit') then amount else 0 end) stored,
  available_delta bigint generated always as (case when kind in ('opening','parent_credit','reject') then amount when kind='reserve' then -amount else 0 end) stored,
  reserved_delta bigint generated always as (case when kind='reserve' then amount when kind in ('approve','reject') then -amount else 0 end) stored,
  spent_delta bigint generated always as (case when kind='approve' then amount else 0 end) stored,
  check (kind='opening' or amount>0),
  check ((kind in ('reserve','approve','reject')) = (request_id is not null)),
  check ((kind='parent_credit') = (client_key is not null))
);
create unique index aa_one_opening on aa_private.aa_star_transactions(profile_id) where kind='opening';
create unique index aa_credit_once on aa_private.aa_star_transactions(profile_id,client_key) where kind='parent_credit';
create unique index aa_one_reservation on aa_private.aa_star_transactions(request_id) where kind='reserve';
create unique index aa_one_decision on aa_private.aa_star_transactions(request_id) where kind in ('approve','reject');
create index aa_ledger_profile on aa_private.aa_star_transactions(profile_id);
create index aa_requests_profile on aa_private.aa_reward_requests(profile_id,created_at desc);
create index aa_profiles_family on aa_private.aa_profiles(family_id);
create index aa_rewards_family on aa_private.aa_rewards(family_id);

-- All direct table access is denied: RPCs below check ownership explicitly.
-- Enabling RLS without permissive policies is an additional deny-by-default layer.
alter table aa_private.aa_families enable row level security;
alter table aa_private.aa_profiles enable row level security;
alter table aa_private.aa_devices enable row level security;
alter table aa_private.aa_pairings enable row level security;
alter table aa_private.aa_rewards enable row level security;
alter table aa_private.aa_reward_requests enable row level security;
alter table aa_private.aa_star_transactions enable row level security;
revoke all on aa_private.aa_families,aa_private.aa_profiles,aa_private.aa_devices,aa_private.aa_pairings,aa_private.aa_rewards,aa_private.aa_reward_requests,aa_private.aa_star_transactions from public,anon,authenticated;

create index aa_devices_profile on aa_private.aa_devices(profile_id);
create index aa_pairings_profile on aa_private.aa_pairings(profile_id);
create index aa_pairings_redeemer on aa_private.aa_pairings(redeemed_by) where redeemed_by is not null;
create index aa_requests_reward on aa_private.aa_reward_requests(reward_id);
create index aa_ledger_request on aa_private.aa_star_transactions(request_id) where request_id is not null;

-- Confirm the session still exists, even if a signed JWT has not expired.
create function aa_private.aa_session_active() returns boolean
language sql stable security definer set search_path='' as $$
  select auth.uid() is not null and exists(
    select 1 from auth.sessions s where s.id=(auth.jwt()->>'session_id')::uuid
      and s.user_id=auth.uid() and (s.not_after is null or s.not_after>now())
  )
$$;
revoke all on function aa_private.aa_session_active() from public,anon,authenticated;

-- Private helpers. All SECURITY DEFINER functions have pinned search_path.
create function aa_private.aa_parent_family() returns uuid
language plpgsql stable security definer set search_path='' as $$
declare f uuid;
begin
  if not aa_private.aa_session_active() or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'Parent authentication required' using errcode='42501';
  end if;
  select id into f from aa_private.aa_families where owner_id=auth.uid();
  if f is null then raise exception 'Family not found' using errcode='42501'; end if;
  return f;
end $$;
create function aa_private.aa_paired_profile() returns uuid
language plpgsql stable security definer set search_path='' as $$
declare p uuid;
begin
  if not aa_private.aa_session_active() or not coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then raise exception 'Child authentication required' using errcode='42501'; end if;
  select profile_id into p from aa_private.aa_devices where user_id=auth.uid() and revoked_at is null;
  if p is null then raise exception 'Device not paired' using errcode='42501'; end if;
  return p;
end $$;

create function aa_private.aa_create_family() returns uuid
language plpgsql security definer set search_path='' as $$
declare f uuid;
begin
  if not aa_private.aa_session_active() or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'Permanent parent account required' using errcode='42501';
  end if;
  insert into aa_private.aa_families(owner_id) values(auth.uid())
  on conflict(owner_id) do update set owner_id=excluded.owner_id returning id into f;
  insert into aa_private.aa_profiles(family_id,local_key,grade,label)
  values(f,'9',3,'Äventyraren'),(f,'11',5,'Upptäckaren'),(f,'12',6,'Forskaren')
  on conflict(family_id,local_key) do nothing;
  return f;
end $$;

create function aa_private.aa_new_pairing(p_profile uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare f uuid; c uuid; expires timestamptz;
begin
  f:=aa_private.aa_parent_family();
  perform 1 from aa_private.aa_profiles where id=p_profile and family_id=f for no key update;
  if not found then raise exception 'Profile not owned' using errcode='42501'; end if;
  update aa_private.aa_pairings set cancelled_at=now() where profile_id=p_profile and redeemed_at is null and cancelled_at is null;
  insert into aa_private.aa_pairings(profile_id) values(p_profile) returning code,expires_at into c,expires;
  return jsonb_build_object('code',c,'expires_at',expires);
end $$;

create function aa_private.aa_pair_device(p_code uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare invite aa_private.aa_pairings%rowtype; device aa_private.aa_devices%rowtype;
begin
  if not aa_private.aa_session_active() or not coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'Anonymous child session required' using errcode='42501';
  end if;
  select * into invite from aa_private.aa_pairings where code=p_code for update;
  if not found or invite.cancelled_at is not null then
    raise exception 'Invalid pairing' using errcode='42501';
  end if;
  -- Retry after a lost response works only for the same, still active device.
  if invite.redeemed_at is not null then
    if invite.redeemed_by=auth.uid() and exists(select 1 from aa_private.aa_devices where user_id=auth.uid() and profile_id=invite.profile_id and revoked_at is null) then return invite.profile_id; end if;
    raise exception 'Invalid pairing' using errcode='42501';
  end if;
  if invite.expires_at <= now() then raise exception 'Invalid pairing' using errcode='42501'; end if;
  insert into aa_private.aa_devices(user_id,profile_id) values(auth.uid(),invite.profile_id)
  on conflict(user_id) do nothing;
  select * into device from aa_private.aa_devices where user_id=auth.uid() for update;
  if device.profile_id<>invite.profile_id or device.revoked_at is not null then
    raise exception 'Device already paired or revoked' using errcode='42501';
  end if;
  update aa_private.aa_pairings set redeemed_at=now(),redeemed_by=auth.uid() where code=p_code;
  return invite.profile_id;
end $$;

create function aa_private.aa_revoke_device(p_device uuid) returns void
language plpgsql security definer set search_path='' as $$
declare f uuid; p uuid;
begin
  f:=aa_private.aa_parent_family();
  select d.profile_id into p from aa_private.aa_devices d join aa_private.aa_profiles pr on pr.id=d.profile_id where d.user_id=p_device and pr.family_id=f;
  if p is null then raise exception 'Device not owned' using errcode='42501'; end if;
  perform 1 from aa_private.aa_profiles where id=p for no key update;
  update aa_private.aa_devices set revoked_at=coalesce(revoked_at,now()) where user_id=p_device and profile_id=p;
  if not found then raise exception 'Device not owned' using errcode='42501'; end if;
end $$;

create function aa_private.aa_set_reward(p_user_reward uuid,p_title text,p_price integer,p_active boolean default true) returns uuid
language plpgsql security definer set search_path='' as $$
declare f uuid; r uuid;
begin
  f:=aa_private.aa_parent_family();
  if p_user_reward is null then
    insert into aa_private.aa_rewards(family_id,title,price,active) values(f,btrim(p_title),p_price,p_active) returning id into r;
  else
    update aa_private.aa_rewards set title=btrim(p_title),price=p_price,active=p_active
    where id=p_user_reward and family_id=f returning id into r;
    if r is null then raise exception 'Reward not owned' using errcode='42501'; end if;
  end if;
  return r;
end $$;

-- Existing local stars are never silently imported. A parent can approve an
-- opening balance once (including zero). This does NOT alter local XP or stars.
create function aa_private.aa_opening_balance(p_profile uuid,p_amount integer) returns uuid
language plpgsql security definer set search_path='' as $$
declare f uuid; e aa_private.aa_star_transactions%rowtype; r uuid;
begin
  f:=aa_private.aa_parent_family();
  perform 1 from aa_private.aa_profiles where id=p_profile and family_id=f for no key update;
  if not found then raise exception 'Profile not owned' using errcode='42501'; end if;
  select * into e from aa_private.aa_star_transactions where profile_id=p_profile and kind='opening';
  if found then
    if e.amount<>p_amount then raise exception 'Opening balance already recorded'; end if;
    return e.id;
  end if;
  insert into aa_private.aa_star_transactions(profile_id,kind,amount) values(p_profile,'opening',p_amount) returning id into r;
  return r;
end $$;

-- Parent-only manual credit for reviewed learning, not an unrestricted child
-- balance update. Automatic diagnostic credit requires a separate trusted
-- receipt-validation path and must not invoke this function as the child.
create function aa_private.aa_parent_credit(p_profile uuid,p_amount integer,p_key uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare f uuid; e aa_private.aa_star_transactions%rowtype; r uuid;
begin
  f:=aa_private.aa_parent_family();
  perform 1 from aa_private.aa_profiles where id=p_profile and family_id=f for no key update;
  if not found then raise exception 'Profile not owned' using errcode='42501'; end if;
  select * into e from aa_private.aa_star_transactions where profile_id=p_profile and kind='parent_credit' and client_key=p_key;
  if found then
    if e.amount<>p_amount then raise exception 'Credit key already used'; end if;
    return e.id;
  end if;
  insert into aa_private.aa_star_transactions(profile_id,kind,amount,client_key)
  values(p_profile,'parent_credit',p_amount,p_key) returning id into r;
  return r;
end $$;

-- A profile row is the mutex for all wallet mutations. This prevents two
-- concurrent requests from reserving the same stars.
create function aa_private.aa_request_reward(p_reward uuid,p_key uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare p uuid; f uuid; r aa_private.aa_rewards%rowtype; existing aa_private.aa_reward_requests%rowtype; balance bigint; requestid uuid;
begin
  p:=aa_private.aa_paired_profile();
  select family_id into f from aa_private.aa_profiles where id=p for no key update;
  -- Recheck revocation after taking the shared profile lock.
  perform 1 from aa_private.aa_devices where user_id=auth.uid() and profile_id=p and revoked_at is null for share;
  if not found then raise exception 'Device not paired' using errcode='42501'; end if;
  select * into existing from aa_private.aa_reward_requests where profile_id=p and client_key=p_key;
  if found then
    if existing.reward_id<>p_reward then raise exception 'Request key already used'; end if;
    return existing.id;
  end if;
  select * into r from aa_private.aa_rewards where id=p_reward and family_id=f and active for share;
  if not found then raise exception 'Reward unavailable' using errcode='42501'; end if;
  select coalesce(sum(available_delta),0) into balance from aa_private.aa_star_transactions where profile_id=p;
  if balance<r.price then raise exception 'Insufficient available stars'; end if;
  insert into aa_private.aa_reward_requests(profile_id,reward_id,client_key,reward_title,price)
  values(p,r.id,p_key,r.title,r.price) returning id into requestid;
  insert into aa_private.aa_star_transactions(profile_id,kind,amount,request_id)
  values(p,'reserve',r.price,requestid);
  return requestid;
end $$;

create function aa_private.aa_decide_reward(p_request uuid,p_approve boolean) returns text
language plpgsql security definer set search_path='' as $$
declare f uuid; req aa_private.aa_reward_requests%rowtype; p uuid; next_status text;
begin
  f:=aa_private.aa_parent_family();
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

-- A single consistent snapshot for the parent or current paired child. No data
-- about other families or other children is accessible to child sessions.
create function aa_private.aa_wallet_snapshot() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare f uuid; only_profile uuid; parent_mode boolean;
begin
  if not aa_private.aa_session_active() then raise exception 'Authentication required' using errcode='42501'; end if;
  parent_mode:=not coalesce((auth.jwt()->>'is_anonymous')::boolean,false);
  if parent_mode then f:=aa_private.aa_parent_family();
  else
    only_profile:=aa_private.aa_paired_profile();
    select family_id into f from aa_private.aa_profiles where id=only_profile;
  end if;
  return jsonb_build_object(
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

-- Default PostgreSQL function EXECUTE for PUBLIC is NOT safe for these RPCs.
revoke all on function aa_private.aa_parent_family(), aa_private.aa_paired_profile() from public,anon,authenticated;
revoke all on function aa_private.aa_create_family(), aa_private.aa_new_pairing(uuid), aa_private.aa_pair_device(uuid),
 aa_private.aa_revoke_device(uuid), aa_private.aa_set_reward(uuid,text,integer,boolean), aa_private.aa_opening_balance(uuid,integer),
 aa_private.aa_parent_credit(uuid,integer,uuid), aa_private.aa_request_reward(uuid,uuid), aa_private.aa_decide_reward(uuid,boolean),
 aa_private.aa_wallet_snapshot() from public,anon,authenticated;
grant execute on function aa_private.aa_create_family(), aa_private.aa_new_pairing(uuid), aa_private.aa_pair_device(uuid),
 aa_private.aa_revoke_device(uuid), aa_private.aa_set_reward(uuid,text,integer,boolean), aa_private.aa_opening_balance(uuid,integer),
 aa_private.aa_parent_credit(uuid,integer,uuid), aa_private.aa_request_reward(uuid,uuid), aa_private.aa_decide_reward(uuid,boolean),
 aa_private.aa_wallet_snapshot() to authenticated;
-- Thin, unprivileged API wrappers. Only authenticated sessions may call these.
create function public.aa_create_family() returns uuid
language sql security invoker set search_path='' as $$
 select aa_private.aa_create_family();
$$;
revoke all on function public.aa_create_family() from public,anon,authenticated;
grant execute on function public.aa_create_family() to authenticated;
create function public.aa_new_pairing(p_profile uuid) returns jsonb
language sql security invoker set search_path='' as $$
 select aa_private.aa_new_pairing(p_profile);
$$;
revoke all on function public.aa_new_pairing(uuid) from public,anon,authenticated;
grant execute on function public.aa_new_pairing(uuid) to authenticated;
create function public.aa_pair_device(p_code uuid) returns uuid
language sql security invoker set search_path='' as $$
 select aa_private.aa_pair_device(p_code);
$$;
revoke all on function public.aa_pair_device(uuid) from public,anon,authenticated;
grant execute on function public.aa_pair_device(uuid) to authenticated;
create function public.aa_revoke_device(p_device uuid) returns void
language sql security invoker set search_path='' as $$
 select aa_private.aa_revoke_device(p_device);
$$;
revoke all on function public.aa_revoke_device(uuid) from public,anon,authenticated;
grant execute on function public.aa_revoke_device(uuid) to authenticated;
create function public.aa_set_reward(p_user_reward uuid,p_title text,p_price integer,p_active boolean default true) returns uuid
language sql security invoker set search_path='' as $$
 select aa_private.aa_set_reward(p_user_reward,p_title,p_price,p_active);
$$;
revoke all on function public.aa_set_reward(uuid,text,integer,boolean) from public,anon,authenticated;
grant execute on function public.aa_set_reward(uuid,text,integer,boolean) to authenticated;
create function public.aa_opening_balance(p_profile uuid,p_amount integer) returns uuid
language sql security invoker set search_path='' as $$
 select aa_private.aa_opening_balance(p_profile,p_amount);
$$;
revoke all on function public.aa_opening_balance(uuid,integer) from public,anon,authenticated;
grant execute on function public.aa_opening_balance(uuid,integer) to authenticated;
create function public.aa_parent_credit(p_profile uuid,p_amount integer,p_key uuid) returns uuid
language sql security invoker set search_path='' as $$
 select aa_private.aa_parent_credit(p_profile,p_amount,p_key);
$$;
revoke all on function public.aa_parent_credit(uuid,integer,uuid) from public,anon,authenticated;
grant execute on function public.aa_parent_credit(uuid,integer,uuid) to authenticated;
create function public.aa_request_reward(p_reward uuid,p_key uuid) returns uuid
language sql security invoker set search_path='' as $$
 select aa_private.aa_request_reward(p_reward,p_key);
$$;
revoke all on function public.aa_request_reward(uuid,uuid) from public,anon,authenticated;
grant execute on function public.aa_request_reward(uuid,uuid) to authenticated;
create function public.aa_decide_reward(p_request uuid,p_approve boolean) returns text
language sql security invoker set search_path='' as $$
 select aa_private.aa_decide_reward(p_request,p_approve);
$$;
revoke all on function public.aa_decide_reward(uuid,boolean) from public,anon,authenticated;
grant execute on function public.aa_decide_reward(uuid,boolean) to authenticated;
create function public.aa_wallet_snapshot() returns jsonb
language sql stable security invoker set search_path='' as $$
 select aa_private.aa_wallet_snapshot();
$$;
revoke all on function public.aa_wallet_snapshot() from public,anon,authenticated;
grant execute on function public.aa_wallet_snapshot() to authenticated;
commit;
