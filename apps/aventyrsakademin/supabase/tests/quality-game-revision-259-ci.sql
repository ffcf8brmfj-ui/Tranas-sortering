-- Only disposable CI, after existing duel/family fixtures.
begin;
create temporary table before_game_duel as select * from aa_league.duel_catalog;
create temporary table before_game_family as select * from aa_private.fm_catalog;
create temporary table before_game_millionaire as select * from aa_league.millionaire_catalog;
create temporary table before_game_acl as select oid,proacl,prosecdef,proconfig from pg_proc where oid in ('aa_league.duel_pick(uuid,integer,integer,text)'::regprocedure,'aa_private.fm_api(text,jsonb)'::regprocedure);
\ir ../../tools/quality-game-revision-259.sql
do $test$
begin
 assert (select count(*) from quality_game_edits_259)=81;
 assert (select count(*) from aa_league.duel_catalog where active)=1628;
 assert (select count(*) from aa_private.fm_catalog where active)=3530;
 assert (select count(*) from aa_league.millionaire_catalog)=1636;
 assert not exists(select from before_game_duel b join aa_league.duel_catalog c using(id) where to_jsonb(b)<>(to_jsonb(c)-'active'));
 assert not exists(select from before_game_family b join aa_private.fm_catalog c using(grade,id) where to_jsonb(b)<>(to_jsonb(c)-'active'));
 assert not exists((select * from before_game_millionaire) except (select * from aa_league.millionaire_catalog));
 assert (select count(*) from aa_league.duel_catalog where not active)=8;
 assert (select count(*) from aa_private.fm_catalog where not active)=81;
 assert not exists(select from before_game_acl b join pg_proc p using(oid) where b.proacl is distinct from p.proacl or b.prosecdef<>p.prosecdef or b.proconfig is distinct from p.proconfig);
end $test$;
\ir quality-group-rotation-259-ci.sql
do $test$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); g uuid:=gen_random_uuid(); mid uuid:=gen_random_uuid(); e quality_game_edits_259%rowtype;
begin
 select * into e from quality_game_edits_259 where adult limit 1;
 insert into aa_league.groups(id,name,invite_hash) values(g,'Synthetic quality revision',sha256(convert_to(g::text,'UTF8')));
 insert into aa_league.members(id,group_id,name,avatar,access_hash) values(a,g,'A','🦉',sha256(convert_to(a::text,'UTF8'))),(b,g,'B','🦉',sha256(convert_to(b::text,'UTF8')));
 insert into aa_league.duel_matches(id,group_id,challenger,opponent,invite_request,state,accepted_at,deadline) values(mid,g,a,b,gen_random_uuid(),'active',now(),now()+interval '2 days');
 -- Limit to the one replacement plus its old archived version; old must not be picked.
 update aa_league.duel_catalog set active=false where source_id<>e.new_id;
 assert aa_league.duel_pick(mid,1,e.tier,e.subject);
 assert (select question_id from aa_league.duel_questions where match_id=mid and position=1)='duel-'||e.new_id;
 assert not aa_league.duel_pick(mid,2,e.tier,e.subject);
end $test$;
do $test$
declare u uuid:=gen_random_uuid(); sess uuid:=gen_random_uuid(); f uuid:=gen_random_uuid(); monday date:=date_trunc('week',now() at time zone 'Europe/Stockholm')::date; e quality_game_edits_259%rowtype; tok uuid; r jsonb;
begin
 select * into e from quality_game_edits_259 where adult and family limit 1;
 insert into auth.users(id,is_anonymous) values(u,false);
 insert into auth.sessions(id,user_id) values(sess,u);
 insert into aa_private.aa_families(id,owner_id,test_mode) values(f,u,false);
 insert into aa_private.fm_settings(family_id,next_goal,next_reward) values(f,100,'');
 insert into aa_private.fm_weeks(family_id,week,goal,reward,bonus) values(f,monday,100,'',false);
 insert into aa_private.fm_questions(family_id,week,actor_kind,actor_id,grade,source_id,subject,family_key,prompt,options,answer,explanation)
 select f,monday,'parent',u,20,c.id,c.subject,c.family_key,c.prompt,c.options,c.answer,c.explanation from aa_private.fm_catalog c where c.grade=20 and c.id='fm-'||e.old_id returning token into tok;
 update aa_private.fm_catalog set active=false where grade=20 and id<>'fm-'||e.new_id;
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',sess,'is_anonymous',false,'role','authenticated')::text,true);
 r:=public.aa_family_mission('next');
 assert r->'question'->>'token'=tok::text;
 r:=public.aa_family_mission('answer',jsonb_build_object('token',tok,'selected',e.old_answer));
 assert (r->'feedback'->>'correct')::boolean;
 r:=public.aa_family_mission('next');
 reset role;
 assert exists(select from aa_private.fm_questions where family_id=f and source_id='fm-'||e.new_id and answered_at is null);
 assert (select points from aa_private.fm_weeks w where w.family_id=f and week=monday)=1;
end $test$;
select 'PASS active replacement pools, historical catalogs, pending old family question, new selections and ACL';
rollback;
