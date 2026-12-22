CREATE OR REPLACE FUNCTION aa_private.aa_before_user_created(event jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare code_text text; new_user text; reserved_code uuid; league_intent text; league_hash text;
begin
  -- Parent accounts retain normal Auth email confirmation. The hook changes only anonymous registrations.
  if event->'user'->'is_anonymous' = 'false'::jsonb then return '{}'::jsonb; end if;
  if event->'user'->'is_anonymous' is distinct from 'true'::jsonb then
    return jsonb_build_object('error',jsonb_build_object('http_code',400,'message','Invalid signup'));
  end if;
  -- Adult leagues use their own anonymous admission path. The marker is not an authorization claim.
  -- All league data remains protected by verified session membership and the original code RPC.
  -- Only SHA-256 digests, never raw invitation/personal codes, are accepted in adult metadata.
  league_intent:=event->'user'->'user_metadata'->>'aa_league_signup';
  league_hash:=event->'user'->'user_metadata'->>'aa_league_code_hash';
  if league_intent is not null then
    if event->'user'->'user_metadata' ? 'aa_pairing_code' then
      return jsonb_build_object('error',jsonb_build_object('http_code',400,'message','Invalid league signup'));
    end if;
    if league_intent='create' and league_hash is null then return '{}'::jsonb; end if;
    if league_hash ~ '^[0-9a-f]{64}$' then
      if league_intent='join' and exists(select 1 from aa_league.groups where invite_hash=decode(league_hash,'hex')) then return '{}'::jsonb; end if;
      if league_intent='connect' and exists(select 1 from aa_league.members where access_hash=decode(league_hash,'hex')) then return '{}'::jsonb; end if;
    end if;
    return jsonb_build_object('error',jsonb_build_object('http_code',400,'message','Invalid league signup'));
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
end $function$;
