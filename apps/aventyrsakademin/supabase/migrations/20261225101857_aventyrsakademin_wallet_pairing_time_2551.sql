-- Add the active child's own device pairing time; existing wallet contract and privileges stay intact.
create or replace function aa_private.aa_wallet_snapshot() returns jsonb
language plpgsql stable security definer set search_path='' as $function$
declare snapshot jsonb; paired timestamptz;
begin
 snapshot:=aa_private.aa_wallet_snapshot_scoped(false);
 if snapshot->>'role'='child' then
  select created_at into paired from aa_private.aa_devices
   where user_id=auth.uid() and profile_id=aa_private.aa_paired_profile() and revoked_at is null;
  if paired is null then raise exception 'Device not paired' using errcode='42501';end if;
  snapshot:=snapshot||jsonb_build_object('paired_at',paired);
 end if;
 return snapshot;
end $function$;
