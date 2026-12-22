begin;
-- Prevent public signup of throwaway anonymous users without a real, active invitation.
alter table aa_private.aa_pairings add column signup_user_id uuid;

create function aa_private.aa_before_user_created(event jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare code_text text; new_user text; reserved_code uuid;
begin
  -- Parent accounts retain normal Auth email confirmation. The hook changes only anonymous registrations.
  if event->'user'->'is_anonymous' = 'false'::jsonb then return '{}'::jsonb; end if;
  if event->'user'->'is_anonymous' is distinct from 'true'::jsonb then
    return jsonb_build_object('error',jsonb_build_object('http_code',400,'message','Invalid signup'));
  end if;
  code_text:=event->'user'->'user_metadata'->>'aa_pairing_code';
  new_user:=event->'user'->>'id';
  if code_text is null or new_user is null or code_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' or new_user !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return jsonb_build_object('error',jsonb_build_object('http_code',400,'message','Invalid pairing'));
  end if;
  -- The only use of user metadata is a bearer invitation checked and reserved atomically against the database.
  -- Authorization subsequently depends on the signed session and aa_devices, never user metadata.
  update aa_private.aa_pairings
    set signup_user_id=new_user::uuid
    where code=code_text::uuid and redeemed_at is null and cancelled_at is null and expires_at>now()
      and (signup_user_id is null or signup_user_id=new_user::uuid)
    returning code into reserved_code;
  if reserved_code is null then return jsonb_build_object('error',jsonb_build_object('http_code',400,'message','Invalid pairing')); end if;
  return '{}'::jsonb;
end $$;
revoke all on function aa_private.aa_before_user_created(jsonb) from public,anon,authenticated;
grant usage on schema aa_private to supabase_auth_admin;
grant execute on function aa_private.aa_before_user_created(jsonb) to supabase_auth_admin;

CREATE OR REPLACE FUNCTION aa_private.aa_pair_device(p_code uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if invite.expires_at <= now() or (invite.signup_user_id is not null and invite.signup_user_id <> auth.uid()) then raise exception 'Invalid pairing' using errcode='42501'; end if;
  insert into aa_private.aa_devices(user_id,profile_id) values(auth.uid(),invite.profile_id)
  on conflict(user_id) do nothing;
  select * into device from aa_private.aa_devices where user_id=auth.uid() for update;
  if device.profile_id<>invite.profile_id or device.revoked_at is not null then
    raise exception 'Device already paired or revoked' using errcode='42501';
  end if;
  update aa_private.aa_pairings set redeemed_at=now(),redeemed_by=auth.uid() where code=p_code;
  return invite.profile_id;
end $function$
;
commit;