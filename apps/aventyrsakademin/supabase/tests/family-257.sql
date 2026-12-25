-- Synthetic accounts and answers only; production checks are all rolled back.
begin;
do $test$
declare
 u uuid[]:=array(select gen_random_uuid() from generate_series(1,11));
 sess uuid[]:=array(select gen_random_uuid() from generate_series(1,11));
 f uuid[]:=array(select gen_random_uuid() from generate_series(1,3));
 p uuid[]:=array(select gen_random_uuid() from generate_series(1,5));
 m uuid[]:=array(select gen_random_uuid() from generate_series(1,3));
 g uuid:=gen_random_uuid(); i int; j int; n int:=0; claim jsonb[]:=array[]::jsonb[]; r jsonb;r2 jsonb; q aa_private.fm_questions%rowtype;
 v_token uuid; old_code uuid; code uuid; child_token uuid; denied boolean; payload jsonb; monday date;
 old_wallet bigint;old_league bigint;old_weekly bigint;
begin
 assert (select count(*) from aa_private.fm_catalog where grade=3)=596;
 assert (select count(*) from aa_private.fm_catalog where grade=5)=656;
 assert (select count(*) from aa_private.fm_catalog where grade=6)=650;
 assert (select count(*) from aa_private.fm_catalog where grade=20)=1628;
 assert (select count(*) from aa_private.fm_catalog where grade<>20)=(select count(distinct (grade,subject,family_key)) from aa_private.fm_catalog where grade<>20);
 assert not exists(select 1 from pg_class c join pg_namespace s on s.oid=c.relnamespace where s.nspname='aa_private' and c.relname like 'fm_%' and c.relkind='r' and (not c.relrowsecurity or has_table_privilege('authenticated',c.oid,'select,insert,update,delete') or has_table_privilege('anon',c.oid,'select,insert,update,delete')));
 assert not has_function_privilege('anon','public.aa_family_mission(text,jsonb)','execute');
 assert has_function_privilege('authenticated','public.aa_family_mission(text,jsonb)','execute');
 assert not has_function_privilege('authenticated','aa_private.fm_identity()','execute');n:=n+9;
 select count(*) into old_wallet from aa_private.aa_star_transactions;
 select count(*) into old_league from aa_league.points;select count(*) into old_weekly from aa_league.weekly_attempts;
 for i in 1..11 loop
  insert into auth.users(id,is_anonymous) values(u[i],i not in(1,2));
  insert into auth.sessions(id,user_id) values(sess[i],u[i]);
  claim[i]:=jsonb_build_object('sub',u[i],'session_id',sess[i],'is_anonymous',i not in(1,2),'role','authenticated');
 end loop;
 insert into aa_private.aa_families(id,owner_id,test_mode) values(f[1],u[1],false),(f[2],u[2],false),(f[3],u[1],true);
 insert into aa_private.aa_profiles(id,family_id,local_key,grade,label) values
 (p[1],f[1],'9',3,'Synthetic grade 3'),(p[2],f[1],'11',5,'Synthetic grade 5'),(p[3],f[1],'12',6,'Synthetic grade 6'),(p[4],f[2],'9',3,'Outside'),(p[5],f[3],'9',3,'Test');
 for i in 1..5 loop insert into aa_private.aa_devices(user_id,profile_id) values(u[i+2],p[i]);end loop;
 insert into aa_league.groups(id,name,invite_hash) values(g,'Synthetic family',sha256(convert_to(g::text,'UTF8')));
 for i in 1..3 loop
  insert into aa_league.members(id,group_id,name,avatar,access_hash) values(m[i],g,'Synthetic family adult '||i,'🦉',sha256(convert_to(m[i]::text,'UTF8')));
  insert into aa_league.devices(uid,member_id) values(u[i+7],m[i]);
 end loop;
 -- Revoked/test child cannot fall back to league even if a league device exists.
 insert into aa_league.devices(uid,member_id) values(u[7],m[1]);
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',claim[11]::text,true);
 denied:=false;begin perform public.aa_family_mission('status');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 perform set_config('request.jwt.claims',claim[7]::text,true);
 denied:=false;begin perform public.aa_family_mission('status');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 perform set_config('request.jwt.claims',(claim[3]||jsonb_build_object('session_id',gen_random_uuid()))::text,true);
 denied:=false;begin perform public.aa_family_mission('status');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 perform set_config('request.jwt.claims',(claim[3]||jsonb_build_object('is_anonymous',false))::text,true);
 denied:=false;begin perform public.aa_family_mission('status');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 perform set_config('request.jwt.claims',claim[3]::text,true);
 r:=public.aa_family_mission('status');assert r->>'role'='child' and r->>'configured'='false';
 denied:=false;begin perform public.aa_family_mission('configure','{"goal":10,"reward":"","bonus":false}');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+2;
 perform set_config('request.jwt.claims',claim[1]::text,true);
 r:=public.aa_family_mission('status');assert r->>'role'='parent' and r->>'configured'='false';
 denied:=false;begin perform public.aa_family_mission('configure','{"goal":0,"reward":"","bonus":false}');exception when invalid_parameter_value then denied:=true;end;assert denied;n:=n+2;
 r:=public.aa_family_mission('configure','{"goal":5,"reward":"Synthetic celebration","bonus":false}');
 monday:=(r->'week'->>'week')::date;
 assert monday=date_trunc('week',clock_timestamp() at time zone 'Europe/Stockholm')::date and r->'week'->>'goal'='5' and r->'week'->>'bonus'='false' and r->'week'->>'points'='0';n:=n+1;
 r:=public.aa_family_mission('configure','{"goal":20,"reward":"Future","bonus":true}');
 assert r->'week'->>'goal'='5' and r->'week'->>'reward'='Synthetic celebration' and r->'week'->>'bonus'='false' and r->'settings'->>'goal'='20' and r->'settings'->>'bonus'='true';n:=n+1;
 denied:=false;begin perform public.aa_family_mission('celebrate',jsonb_build_object('week',monday));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 r:=public.aa_family_mission('invite');old_code:=(r->>'invite_code')::uuid;
 r:=public.aa_family_mission('invite');code:=(r->>'invite_code')::uuid;assert old_code<>code;n:=n+1;
 perform set_config('request.jwt.claims',claim[8]::text,true);
 r:=public.aa_family_mission('status');assert r->>'connected'='false' and not r?'week';
 denied:=false;begin perform public.aa_family_mission('join',jsonb_build_object('code',old_code));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+2;
 r:=public.aa_family_mission('join',jsonb_build_object('code',code));assert r->>'connected'='true' and r->>'role'='adult' and r->>'grade'='20' and not r?'settings' and not r?'adults';n:=n+1;
 perform set_config('request.jwt.claims',claim[9]::text,true);
 denied:=false;begin perform public.aa_family_mission('join',jsonb_build_object('code',code));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 -- Parent + all three child age groups + invited adult contribute. Wrong answers and replays tested.
 for i in 1..8 loop
  if i not in (1,3,4,5,8) then continue;end if;
  perform set_config('request.jwt.claims',claim[i]::text,true);
  for j in 1..4 loop
   r:=public.aa_family_mission('next',jsonb_build_object('grade',20,'family_id',f[2]));
   assert not (r->'question'?'answer') and not (r->'question'?'explanation') and jsonb_array_length(r->'question'->'options')=4;
   v_token:=(r->'question'->>'token')::uuid;
   r2:=public.aa_family_mission('next');assert r2->'question'=r->'question';
   reset role;select * into q from aa_private.fm_questions x where x.token=v_token;
   assert q.grade=case i when 3 then 3 when 4 then 5 when 5 then 6 else 20 end and q.family_id=f[1];
   if i=3 and j=1 then child_token:=v_token;end if;
   execute 'set local role authenticated';
   if j=1 then
    denied:=false;begin perform public.aa_family_mission('answer',jsonb_build_object('token',v_token,'selected','INVALID'));exception when invalid_parameter_value then denied:=true;end;assert denied;n:=n+1;
   end if;
   payload:=jsonb_build_object('token',v_token,'selected',case when j=1 then (select opt from unnest(q.options) opt where opt<>q.answer limit 1) else q.answer end);
   r:=public.aa_family_mission('answer',payload);assert (r->'feedback'->>'correct')::boolean=(j<>1) and r->'feedback'->>'answer'=q.answer and (r->>'my_points')::int=j-1;
   r2:=public.aa_family_mission('answer',payload);assert r2->'week'->>'points'=r->'week'->>'points';
   denied:=false;begin perform public.aa_family_mission('answer',payload||jsonb_build_object('selected',case when j=1 then q.answer else (select opt from unnest(q.options) opt where opt<>q.answer limit 1) end));exception when invalid_parameter_value then denied:=true;end;assert denied;n:=n+5;
  end loop;
 end loop;
 assert r->'week'->>'points'='15' and r->'week'->>'goal'='5' and r->'settings' is null;n:=n+1;
 -- No cross-family access, spoofing child/parent role, or foreign question token.
 perform set_config('request.jwt.claims',claim[6]::text,true);
 r:=public.aa_family_mission('status',jsonb_build_object('family_id',f[1]));assert r->>'configured'='false';
 denied:=false;begin perform public.aa_family_mission('answer',jsonb_build_object('token',child_token,'selected','anything'));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+2;
 perform set_config('request.jwt.claims',claim[8]::text,true);
 denied:=false;begin perform public.aa_family_mission('answer',jsonb_build_object('token',child_token,'selected','anything'));exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 perform set_config('request.jwt.claims',claim[1]::text,true);
 r:=public.aa_family_mission('celebrate',jsonb_build_object('week',monday));assert r->'week'->>'celebrated'='true' and r->'settings'->>'goal'='20';n:=n+1;
 r:=public.aa_family_mission('pause');assert r->>'enabled'='false';
 perform set_config('request.jwt.claims',claim[3]::text,true);
 denied:=false;begin perform public.aa_family_mission('next');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+2;
 perform set_config('request.jwt.claims',claim[1]::text,true);
 r:=public.aa_family_mission('resume');assert r->>'enabled'='true' and r->'week'->>'points'='15';
 r:=public.aa_family_mission('revoke',jsonb_build_object('member',m[1]));assert jsonb_array_length(r->'adults')=0;
 perform set_config('request.jwt.claims',claim[8]::text,true);
 r:=public.aa_family_mission('status');assert r->>'connected'='false' and not r?'week';n:=n+3;
 -- Separate synthetic family has an earlier frozen week and a different future goal.
 reset role;
 insert into aa_private.fm_settings(family_id,next_goal,next_reward,next_bonus) values(f[2],25,'New week',true);
 insert into aa_private.fm_weeks(family_id,week,goal,reward,bonus,points) values(f[2],monday-7,5,'Previous',false,15);
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',claim[2]::text,true);
 r:=public.aa_family_mission('status');
 assert r->'week'->>'goal'='25' and r->'week'->>'points'='0' and r->'week'->>'bonus'='true' and r->'history'->0->>'goal'='5' and r->'history'->0->>'points'='15';n:=n+1;
 -- Simulate prior week for synthetic family only, to test frozen history and next goal.
 reset role;
 insert into aa_private.fm_weeks(family_id,week,goal,reward,bonus,points,celebrated) values(f[1],monday-7,10,'Earlier',true,30,true);
 update aa_private.aa_devices set revoked_at=clock_timestamp() where user_id=u[3];
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',claim[3]::text,true);
 denied:=false;begin perform public.aa_family_mission('status');exception when insufficient_privilege then denied:=true;end;assert denied;n:=n+1;
 perform set_config('request.jwt.claims',claim[1]::text,true);
 r:=public.aa_family_mission('status');assert r->'history'->0->>'points'='30' and r->'history'->0->>'bonus'='true' and r->'settings'->>'goal'='20';
 reset role;
 assert (select count(*) from aa_private.fm_questions x where x.family_id=f[1])=20;
 assert (select count(*) from aa_private.fm_questions x where x.family_id=f[1] and x.correct)=15;
 assert (select count(*) from aa_private.aa_star_transactions)=old_wallet and (select count(*) from aa_league.points)=old_league and (select count(*) from aa_league.weekly_attempts)=old_weekly;n:=n+4;
 perform set_config('aa.fm_test_count',n::text,true);
end $test$;
select current_setting('aa.fm_test_count')::int as passed_scenarios;
rollback;
