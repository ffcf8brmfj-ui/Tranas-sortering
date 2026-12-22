-- Read-only achievements derived solely from verified league ledgers.
create function aa_league.achievements(p_member uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid:=auth.uid(); m uuid; result jsonb;
begin
 if v_uid is null or not aa_private.aa_session_active()
    or (auth.jwt()->>'is_anonymous') is distinct from 'true'
    or not exists(select 1 from auth.users u where u.id=v_uid and u.is_anonymous)
    or exists(select 1 from aa_private.aa_devices d where d.user_id=v_uid)
 then raise exception 'Separat vuxensession krävs' using errcode='42501';end if;
 select d.member_id into m from aa_league.devices d join aa_league.members mm on mm.id=d.member_id where d.uid=v_uid;
 if m is null or m is distinct from p_member then raise exception 'Ingen giltig spelare' using errcode='42501';end if;
 with levels as (
   select l.subject,l.id,cardinality(l.diagnostic)=5 as checkpoint,p.stars
   from aa_league.levels l left join aa_league.points p on p.level_id=l.id and p.member_id=m
 ), subjects as (
   select subject,count(*) as total,count(stars) as done from levels group by subject
 ), weekly as (
   select a.week,(select count(*) from unnest(a.results) r(ok) where ok) as score
   from aa_league.weekly_attempts a where a.member_id=m and a.completed_at is not null and cardinality(a.results)=10
 ), records as (
   select score,max(score) over(order by week rows between unbounded preceding and 1 preceding) as prior_best from weekly
 )
 select jsonb_build_object(
   'member',m,
   'levels',(select count(stars) from levels),
   'diagnoses',(select count(stars) from levels where checkpoint),
   'perfect',(select count(*) from levels where checkpoint and stars=11),
   'bestCheckpoint',(select max(stars) from levels where checkpoint),
   'subjects',(select count(*) from subjects where done>0),
   'completedSubjects',(select count(*) from subjects where done=total),
   'totalSubjects',(select count(*) from subjects),
   'weeklyCompleted',(select count(*) from weekly),
   'weeklyBest',(select max(score) from weekly),
   'weeklyImproved',(select count(*) from records where score>prior_best)
 ) into result;
 return result;
end $$;
create function public.aa_achievements(p_member uuid)
returns jsonb language sql stable security invoker set search_path = '' as $$
 select aa_league.achievements(p_member)
$$;
revoke all on function aa_league.achievements(uuid) from public, anon, authenticated;
revoke all on function public.aa_achievements(uuid) from public, anon, authenticated;
grant execute on function aa_league.achievements(uuid) to authenticated;
grant execute on function public.aa_achievements(uuid) to authenticated;
