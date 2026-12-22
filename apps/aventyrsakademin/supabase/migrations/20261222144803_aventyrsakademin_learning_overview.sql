-- Private, opt-in, per-device summaries. No raw answers or identity strings.
create table aa_private.aa_learning_settings (
 family_id uuid primary key references aa_private.aa_families(id) on delete cascade,
 enabled boolean not null default false
);
create table aa_private.aa_learning_reports (
 device_id uuid primary key references aa_private.aa_devices(user_id) on delete cascade,
 summary jsonb not null check (octet_length(summary::text)<=16000),
 updated_at timestamptz not null default now()
);
alter table aa_private.aa_learning_settings enable row level security;
alter table aa_private.aa_learning_reports enable row level security;
revoke all on aa_private.aa_learning_settings,aa_private.aa_learning_reports from public,anon,authenticated;

create function aa_private.aa_learning_integer(v jsonb,lo integer,hi integer)
returns boolean language sql immutable set search_path='' as $$
 select case when jsonb_typeof(v)='number' and v::text ~ '^-?[0-9]{1,8}$'
 then (v::text)::integer between lo and hi else false end
$$;
revoke all on function aa_private.aa_learning_integer(jsonb,integer,integer) from public,anon,authenticated;

create function aa_private.aa_learning_valid(g integer,s jsonb)
returns boolean language plpgsql immutable set search_path='' as $$
declare limits jsonb:='{"3":[[32,15],[12,8],[13,6],[10,6],[10,6],[11,7],[10,10],[11,11],[10,10],[11,11]],"5":[[32,15],[10,5],[9,3],[8,5],[9,4],[10,8],[8,8],[9,9],[8,8],[8,8],[12,12]],"6":[[19,16],[8,4],[9,4],[8,5],[8,4],[9,5],[8,8],[9,9],[8,8],[8,8],[12,12]]}'; spec jsonb; r jsonb; t jsonb; i integer:=0; n integer; cnt integer; j integer; v integer;
begin
 spec:=limits->g::text;
 if spec is null or jsonb_typeof(s) is distinct from 'array' or octet_length(s::text)>16000 then return false;end if;
 if jsonb_array_length(s)<>5 then return false;end if;
 if not aa_private.aa_learning_integer(s->0,0,1000000) or not aa_private.aa_learning_integer(s->1,0,10000000) or not aa_private.aa_learning_integer(s->2,0,10000) or not aa_private.aa_learning_integer(s->3,0,10000) then return false;end if;
 if (s->>2)::integer>(s->>3)::integer or jsonb_typeof(s->4) is distinct from 'array' then return false;end if;
 if jsonb_array_length(s->4)<>jsonb_array_length(spec) then return false;end if;
 for r in select value from jsonb_array_elements(s->4) loop
  n:=(spec->i->>0)::integer;cnt:=(spec->i->>1)::integer;i:=i+1;
  if jsonb_typeof(r) is distinct from 'array' then return false;end if;
  if jsonb_array_length(r)<>11 then return false;end if;
  if not aa_private.aa_learning_integer(r->0,0,n) or not aa_private.aa_learning_integer(r->1,0,(n+4)/5) or not aa_private.aa_learning_integer(r->2,0,1000000) or not aa_private.aa_learning_integer(r->3,0,1000000) or not aa_private.aa_learning_integer(r->4,-1,5) or not aa_private.aa_learning_integer(r->5,0,n) then return false;end if;
  if (r->>1)::integer>(r->>0)::integer or (r->>3)::integer>(r->>2)::integer then return false;end if;
  v:=(r->>5)::integer;
  if ((r->>4)::integer=-1 and v<>0) or ((r->>4)::integer>=0 and (v=0 or (v%5<>0 and v<>n))) then return false;end if;
  for j in 6..9 loop
   if not aa_private.aa_learning_integer(r->j,0,10) then return false;end if;
  end loop;
  if (r->>7)::integer>(r->>6)::integer or (r->>9)::integer>(r->>8)::integer or jsonb_typeof(r->10) is distinct from 'array' then return false;end if;
  if jsonb_array_length(r->10)<>cnt then return false;end if;
  for t in select value from jsonb_array_elements(r->10) loop
   if jsonb_typeof(t) is distinct from 'array' then return false;end if;
   if jsonb_array_length(t)<>3 then return false;end if;
   if not aa_private.aa_learning_integer(t->0,0,8) or not aa_private.aa_learning_integer(t->1,0,8) or not aa_private.aa_learning_integer(t->2,0,3) then return false;end if;
   if (t->>1)::integer>(t->>0)::integer or ((t->>0)::integer=0)<>((t->>2)::integer=0) then return false;end if;
  end loop;
 end loop;
 return true;
end $$;
revoke all on function aa_private.aa_learning_valid(integer,jsonb) from public,anon,authenticated;

create function aa_private.aa_learning_share(p_enabled boolean)
returns void language plpgsql security definer set search_path='' as $$
declare f uuid:=aa_private.aa_parent_family_scoped(false);
begin
 if p_enabled is null then raise exception 'Invalid sharing setting' using errcode='22023';end if;
 perform 1 from aa_private.aa_families where id=f for update;
 insert into aa_private.aa_learning_settings(family_id,enabled) values(f,p_enabled)
 on conflict(family_id) do update set enabled=excluded.enabled;
 if not p_enabled then
  delete from aa_private.aa_learning_reports r using aa_private.aa_devices d,aa_private.aa_profiles p
   where r.device_id=d.user_id and d.profile_id=p.id and p.family_id=f;
 end if;
end $$;
create function aa_private.aa_learning_upload(p_profile uuid,p_revision text,p_summary jsonb)
returns text language plpgsql security definer set search_path='' as $$
declare paired uuid:=aa_private.aa_paired_profile(); f uuid; g integer;
begin
 if p_profile is distinct from paired then raise exception 'Wrong profile' using errcode='42501';end if;
 select p.family_id,p.grade into f,g from aa_private.aa_profiles p join aa_private.aa_families fam on fam.id=p.family_id where p.id=paired and not fam.test_mode;
 if f is null then raise exception 'Wrong learning scope' using errcode='42501';end if;
 perform 1 from aa_private.aa_families where id=f for update;
 -- Recheck after lock. A revocation racing this upload cannot leave a visible report.
 perform 1 from aa_private.aa_devices where user_id=auth.uid() and profile_id=paired and revoked_at is null for share;
 if not found then raise exception 'Device not paired' using errcode='42501';end if;
 if not exists(select 1 from aa_private.aa_learning_settings where family_id=f and enabled) then return 'disabled';end if;
 if p_revision is distinct from '2.36' or not coalesce(aa_private.aa_learning_valid(g,p_summary),false) then raise exception 'Invalid learning summary' using errcode='22023';end if;
 insert into aa_private.aa_learning_reports(device_id,summary,updated_at) values(auth.uid(),p_summary,now())
 on conflict(device_id) do update set summary=excluded.summary,updated_at=excluded.updated_at
 where aa_learning_reports.summary is distinct from excluded.summary or aa_learning_reports.updated_at<now()-interval '10 minutes';
 return 'stored';
end $$;

create function aa_private.aa_learning_parent()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare f uuid:=aa_private.aa_parent_family_scoped(false); enabled boolean;
begin
 select s.enabled into enabled from aa_private.aa_learning_settings s where s.family_id=f;
 return jsonb_build_object('enabled',coalesce(enabled,false),'reports',case when coalesce(enabled,false) then coalesce((
 select jsonb_agg(jsonb_build_object('device_id',d.user_id,'profile_id',p.id,'summary',r.summary,'updated_at',r.updated_at) order by r.updated_at desc)
 from aa_private.aa_learning_reports r join aa_private.aa_devices d on d.user_id=r.device_id join aa_private.aa_profiles p on p.id=d.profile_id
 where p.family_id=f and d.revoked_at is null),'[]'::jsonb) else '[]'::jsonb end);
end $$;

-- Existing device-revocation flow also deletes that device's learning report.
create function aa_private.aa_learning_revoke_cleanup() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.revoked_at is not null then delete from aa_private.aa_learning_reports where device_id=new.user_id;end if;
 return new;
end $$;
revoke all on function aa_private.aa_learning_revoke_cleanup() from public,anon,authenticated;
create trigger aa_learning_revoke_cleanup after update of revoked_at on aa_private.aa_devices for each row execute function aa_private.aa_learning_revoke_cleanup();

revoke all on function aa_private.aa_learning_share(boolean),aa_private.aa_learning_upload(uuid,text,jsonb),aa_private.aa_learning_parent() from public,anon,authenticated;
grant execute on function aa_private.aa_learning_share(boolean),aa_private.aa_learning_upload(uuid,text,jsonb),aa_private.aa_learning_parent() to authenticated;
create function public.aa_learning_share(p_enabled boolean) returns void language sql security invoker set search_path='' as $$select aa_private.aa_learning_share(p_enabled)$$;
create function public.aa_learning_upload(p_profile uuid,p_revision text,p_summary jsonb) returns text language sql security invoker set search_path='' as $$select aa_private.aa_learning_upload(p_profile,p_revision,p_summary)$$;
create function public.aa_learning_parent() returns jsonb language sql stable security invoker set search_path='' as $$select aa_private.aa_learning_parent()$$;
revoke all on function public.aa_learning_share(boolean),public.aa_learning_upload(uuid,text,jsonb),public.aa_learning_parent() from public,anon,authenticated;
grant execute on function public.aa_learning_share(boolean),public.aa_learning_upload(uuid,text,jsonb),public.aa_learning_parent() to authenticated;
