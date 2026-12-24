begin;
do $test$
declare
 uid1 uuid:=gen_random_uuid();uid2 uuid:=gen_random_uuid();uid3 uuid:=gen_random_uuid();
 m1 uuid:=gen_random_uuid();m2 uuid:=gen_random_uuid();m3 uuid:=gen_random_uuid();
 g1 uuid:=gen_random_uuid();g2 uuid:=gen_random_uuid();
 ids jsonb; ans jsonb; payload jsonb; result jsonb; wrong text; rejected int:=0;
begin
 assert (select count(*) from aa_league.millionaire_catalog)=1468;
 assert (select count(*) from aa_league.questions)=1778;
 assert (select count(*) from aa_league.weekly_pool)=1778;
 assert not has_table_privilege('authenticated','aa_league.millionaire_catalog','select');
 assert not has_table_privilege('authenticated','aa_league.millionaire_best','insert');
 assert not has_function_privilege('anon','public.aa_millionaire(text,jsonb)','execute');
 insert into auth.users(id,is_anonymous) values(uid1,true),(uid2,true),(uid3,true);
 insert into aa_league.groups(id,name,invite_hash) values(g1,'Synthetic millionaire 1',sha256(convert_to(g1::text,'UTF8'))),(g2,'Synthetic millionaire 2',sha256(convert_to(g2::text,'UTF8')));
 insert into aa_league.members(id,group_id,name,avatar,access_hash) values
 (m1,g1,'Test A','🦁',sha256(convert_to(m1::text,'UTF8'))),(m2,g1,'Test B','🦊',sha256(convert_to(m2::text,'UTF8'))),(m3,g2,'Test C','🦉',sha256(convert_to(m3::text,'UTF8')));
 insert into aa_league.devices(uid,member_id) values(uid1,m1),(uid2,m2),(uid3,m3);
 perform set_config('request.jwt.claim.sub',uid1::text,true);
 assert (public.aa_millionaire('identity','{}')->>'member')::uuid=m1;
 with q as (select *,row_number() over(partition by tier order by id) as rn from aa_league.millionaire_catalog where subject='matte')
 select jsonb_agg(id order by tier,rn),jsonb_agg(jsonb_build_object('id',id,'selected',answer) order by tier,rn) into ids,ans from q where rn<=case tier when 1 then 3 when 2 then 2 when 3 then 4 else 3 end;
 assert jsonb_array_length(ids)=15;
 payload:=jsonb_build_object('mode','matte','ids',ids,'answers',ans,'lines',jsonb_build_array('hint','halve'),'reason','win');
 result:=public.aa_millionaire('submit',payload);
 assert (result->>'score')::int=1000000;
 assert result->'earned'='{"matte:5":1,"matte:10":2,"matte:15":3}'::jsonb;
 perform public.aa_millionaire('submit',payload);
 assert (select count(*) from aa_league.millionaire_best where member_id=m1)=1;
 -- Duplicate question, false win, invalid option, wrong subject, duplicate lifeline and invalid outcome.
 begin perform public.aa_millionaire('submit',jsonb_set(payload,'{ids,1}',ids->0));raise exception 'duplicate accepted';exception when invalid_parameter_value then rejected:=rejected+1;end;
 begin perform public.aa_millionaire('submit',jsonb_set(payload,'{answers}',ans-14));raise exception 'false win accepted';exception when invalid_parameter_value then rejected:=rejected+1;end;
 begin perform public.aa_millionaire('submit',jsonb_set(payload,'{answers,0,selected}','"not an option"'));raise exception 'invalid answer accepted';exception when invalid_parameter_value then rejected:=rejected+1;end;
 begin perform public.aa_millionaire('submit',jsonb_set(payload,'{mode}','"historia"'));raise exception 'wrong subject accepted';exception when invalid_parameter_value then rejected:=rejected+1;end;
 begin perform public.aa_millionaire('submit',jsonb_set(payload,'{lines}','["hint","hint"]'));raise exception 'duplicate line accepted';exception when invalid_parameter_value then rejected:=rejected+1;end;
 begin perform public.aa_millionaire('submit',jsonb_set(payload,'{reason}','"bogus"'));raise exception 'bad reason accepted';exception when invalid_parameter_value then rejected:=rejected+1;end;
 assert rejected=6;
 perform set_config('request.jwt.claim.sub',uid2::text,true);
 result:=public.aa_millionaire('submit',jsonb_set(payload,'{lines}','[]'));
 assert (result->>'score')::int=1000000;
 assert public.aa_millionaire('board','{"mode":"matte"}')->0->>'name'='Test B';
 -- Lower score cannot overwrite record; milestone credit stays unchanged.
 result:=public.aa_millionaire('submit',jsonb_set(jsonb_set(payload,'{answers}',ans-14-13-12-11-10-9-8-7-6-5),'{reason}','"cashout"'));
 assert (result->>'score')::int=2500;
 assert (select score from aa_league.millionaire_best where member_id=m2 and mode='matte')=1000000;
 perform set_config('request.jwt.claim.sub',uid3::text,true);
 assert public.aa_millionaire('board','{"mode":"matte"}')='[]';
 perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
 begin perform public.aa_millionaire('identity','{}');raise exception 'unpaired accepted';exception when insufficient_privilege then rejected:=rejected+1;end;
 assert rejected=7;
 assert not exists(select from aa_league.points where member_id in (m1,m2,m3));
 assert not exists(select from aa_league.weekly_attempts where member_id in (m1,m2,m3));
end $test$;
rollback;
