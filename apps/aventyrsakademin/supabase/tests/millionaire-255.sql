begin;
do $test$
declare
 uid uuid:=gen_random_uuid(); mid uuid:=gen_random_uuid(); gid uuid:=gen_random_uuid();
 ids jsonb; ans jsonb; payload jsonb; result jsonb; n int; rev int;
begin
 assert (select count(*) from aa_league.millionaire_catalog)=1628;
 assert (select count(*) from aa_league.millionaire_catalog where id like 'mil-253-%')=120;
 assert (select count(*) from aa_league.millionaire_catalog where id like 'mil-255-%')=40;
 assert (select count(*) from aa_league.millionaire_catalog where id like 'mil-252-%')=80;
 assert (select count(*) from aa_league.questions)=1778;
 assert (select count(*) from aa_league.weekly_pool)=1778;
 assert not has_table_privilege('authenticated','aa_league.millionaire_catalog','select');
 assert not has_table_privilege('authenticated','aa_league.millionaire_best','insert');
 insert into auth.users(id,is_anonymous) values(uid,true);
 insert into aa_league.groups(id,name,invite_hash) values(gid,'Synthetic expansion 255',sha256(convert_to(gid::text,'UTF8')));
 insert into aa_league.members(id,group_id,name,avatar,access_hash) values(mid,gid,'Test expansion','🦁',sha256(convert_to(mid::text,'UTF8')));
 insert into aa_league.devices(uid,member_id) values(uid,mid);
 perform set_config('request.jwt.claim.sub',uid::text,true);
 for rev in 252..255 loop
  if rev=254 then continue; end if;
  with q as (
   select *,row_number() over(partition by tier order by
     case when rev=255 and id like 'mil-255-%' then 0 when rev>=253 and id like 'mil-253-%' then 1 else 2 end,id) as rn
   from aa_league.millionaire_catalog where subject='matte' and (rev>=253 or id not like 'mil-253-%') and (rev=255 or id not like 'mil-255-%')
  ) select jsonb_agg(id order by tier,rn),jsonb_agg(jsonb_build_object('id',id,'selected',answer) order by tier,rn),count(*) filter(where id like 'mil-255-%') into ids,ans,n
  from q where rn<=case tier when 1 then 3 when 2 then 2 when 3 then 4 else 3 end;
  assert jsonb_array_length(ids)=15;
  assert n=case when rev=255 then 4 else 0 end;
  payload:=jsonb_build_object('mode','matte','ids',ids,'answers',ans,'lines',jsonb_build_array('hint'),'reason','win');
  result:=public.aa_millionaire('submit',payload);
  assert (result->>'score')::int=1000000;
  assert result->'earned'='{"matte:5":1,"matte:10":2,"matte:15":3}'::jsonb;
 end loop;
 assert (select count(*) from aa_league.millionaire_best where member_id=mid)=1;
 assert not exists(select from aa_league.points where member_id=mid);
 assert not exists(select from aa_league.weekly_attempts where member_id=mid);
end $test$;
rollback;
