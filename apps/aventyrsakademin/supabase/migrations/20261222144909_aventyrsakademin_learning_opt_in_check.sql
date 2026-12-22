-- Check the family's choice before transferring even the numeric summary.
create function aa_private.aa_learning_child_enabled(p_profile uuid)
returns boolean language plpgsql stable security definer set search_path='' as $$
declare paired uuid:=aa_private.aa_paired_profile(); f uuid;
begin
 if p_profile is distinct from paired then raise exception 'Wrong profile' using errcode='42501';end if;
 select p.family_id into f from aa_private.aa_profiles p join aa_private.aa_families a on a.id=p.family_id where p.id=paired and not a.test_mode;
 if f is null then raise exception 'Wrong learning scope' using errcode='42501';end if;
 return exists(select 1 from aa_private.aa_learning_settings where family_id=f and enabled);
end $$;
revoke all on function aa_private.aa_learning_child_enabled(uuid) from public,anon,authenticated;
grant execute on function aa_private.aa_learning_child_enabled(uuid) to authenticated;
create function public.aa_learning_child_enabled(p_profile uuid) returns boolean language sql stable security invoker set search_path='' as $$select aa_private.aa_learning_child_enabled(p_profile)$$;
revoke all on function public.aa_learning_child_enabled(uuid) from public,anon,authenticated;
grant execute on function public.aa_learning_child_enabled(uuid) to authenticated;
