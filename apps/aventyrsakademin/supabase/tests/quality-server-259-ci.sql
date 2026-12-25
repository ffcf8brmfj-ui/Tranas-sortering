-- ONLY disposable CI PostgreSQL. Do not execute this fixture in production.
begin;
create table aa_league.weekly_pool(id text primary key,subject text,prompt text,options text[],answer text,explanation text);
create table aa_league.weekly_rounds(week date primary key,question_ids text[]);
insert into aa_league.weekly_pool select source_id,subject,prompt,options,answer,explanation from aa_league.duel_catalog;
insert into aa_league.weekly_rounds values ('2026-12-21',array['adult-matte-01-q01']);
create temporary table before_weekly as select * from aa_league.weekly_pool;
create temporary table before_duel as select * from aa_league.duel_catalog;
create temporary table before_family as select * from aa_private.fm_catalog;
create temporary table before_functions as
 select oid,proacl,prosecdef,proconfig from pg_proc where oid in ('aa_league.duel_pick(uuid,integer,integer,text)'::regprocedure,'aa_private.fm_api(text,jsonb)'::regprocedure);
\ir ../../tools/quality-server-259.sql
do $test$
begin
 assert (select count(*) from before_duel)=(select count(*) from aa_league.duel_catalog);
 assert (select count(*) from before_family)=(select count(*) from aa_private.fm_catalog);
 assert (select count(*) from before_weekly)=(select count(*) from aa_league.weekly_pool);
 assert not exists(select 1 from before_duel b join aa_league.duel_catalog c using(id) where (to_jsonb(b)-'explanation')<>(to_jsonb(c)-'explanation'));
 assert not exists(select 1 from before_family b join aa_private.fm_catalog c using(grade,id) where (to_jsonb(b)-'explanation')<>(to_jsonb(c)-'explanation'));
 assert not exists(select 1 from before_weekly b join aa_league.weekly_pool c using(id) where (to_jsonb(b)-'explanation')<>(to_jsonb(c)-'explanation'));
 assert (select explanation from aa_league.weekly_pool where id='adult-matte-01-q01')=(select explanation from before_weekly where id='adult-matte-01-q01');
 assert exists(select 1 from before_weekly b join aa_league.weekly_pool c using(id) where b.explanation<>c.explanation);
 assert exists(select 1 from before_duel b join aa_league.duel_catalog c using(id) where b.explanation<>c.explanation);
 assert exists(select 1 from before_family b join aa_private.fm_catalog c using(grade,id) where b.explanation<>c.explanation);
 assert not exists(select 1 from before_functions b join pg_proc p using(oid) where b.proacl is distinct from p.proacl or b.prosecdef<>p.prosecdef or b.proconfig is distinct from p.proconfig);
end $test$;
-- Start direct fixture of a previous match where all but one group have been seen.
do $test$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); g uuid:=gen_random_uuid(); old_match uuid:=gen_random_uuid(); new_match uuid:=gen_random_uuid(); wanted text; q aa_league.duel_questions%rowtype;
begin
 insert into aa_league.groups(id,name,invite_hash) values(g,'Synthetic quality',sha256(convert_to(g::text,'UTF8')));
 insert into aa_league.members(id,group_id,name,avatar,access_hash) values(a,g,'A','🦉',sha256(convert_to(a::text,'UTF8'))),(b,g,'B','🦉',sha256(convert_to(b::text,'UTF8')));
 insert into aa_league.duel_matches(id,group_id,challenger,opponent,invite_request,state,accepted_at,deadline,closed_at,reason) values(old_match,g,a,b,gen_random_uuid(),'expired',now()-interval '3 days',now()-interval '1 day',now()-interval '1 day','deadline');
 insert into aa_league.duel_matches(id,group_id,challenger,opponent,invite_request,state,accepted_at,deadline) values(new_match,g,a,b,gen_random_uuid(),'active',now(),now()+interval '2 days');
 select family_key into wanted from aa_league.duel_catalog where subject='matte' and tier=1 order by family_key limit 1;
 insert into aa_league.duel_questions(match_id,position,question_id,subject,tier,family_key,prompt,options,answer,explanation)
 select old_match,row_number() over(order by c.id),c.id,c.subject,c.tier,c.family_key,c.prompt,c.options,c.answer,c.explanation
 from (select distinct on(family_key) * from aa_league.duel_catalog where subject='matte' and tier=1 and family_key<>wanted order by family_key,id) c;
 assert aa_league.duel_pick(new_match,1,1,'matte');
 select * into q from aa_league.duel_questions where match_id=new_match and position=1;
 assert q.family_key=wanted,'must choose unseen group from previous matches';
 assert aa_league.duel_pick(new_match,2,1,'matte');
 assert (select count(distinct family_key) from aa_league.duel_questions where match_id=new_match)=2;
 -- Simulated previous week: all but one age-specific group seen by this same parent.
end $test$;
do $test$
declare u uuid:=gen_random_uuid(); sess uuid:=gen_random_uuid(); f uuid:=gen_random_uuid(); monday date:=date_trunc('week',now() at time zone 'Europe/Stockholm')::date; wanted text; r jsonb; q aa_private.fm_questions%rowtype;
begin
 insert into auth.users(id,is_anonymous) values(u,false);
 insert into auth.sessions(id,user_id) values(sess,u);
 insert into aa_private.aa_families(id,owner_id,test_mode) values(f,u,false);
 insert into aa_private.fm_settings(family_id,next_goal,next_reward) values(f,100,'');
 insert into aa_private.fm_weeks(family_id,week,goal,reward,bonus) values(f,monday-7,100,'',false);
 select family_key into wanted from aa_private.fm_catalog where grade=20 order by family_key limit 1;
 insert into aa_private.fm_questions(family_id,week,actor_kind,actor_id,grade,source_id,subject,family_key,prompt,options,answer,explanation,selected,answered_at)
 select f,monday-7,'parent',u,20,c.id,c.subject,c.family_key,c.prompt,c.options,c.answer,c.explanation,c.answer,now()-interval '7 days'
 from (select distinct on(subject,family_key) * from aa_private.fm_catalog where grade=20 and family_key<>wanted order by subject,family_key,id) c;
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',sess,'is_anonymous',false,'role','authenticated')::text,true);
 r:=public.aa_family_mission('next');
 reset role;
 select * into q from aa_private.fm_questions where family_id=f and week=monday and actor_id=u;
 assert q.family_key=wanted,'must choose unseen group from previous weeks';
 assert q.answered_at is null;
 execute 'set local role authenticated';
 r:=public.aa_family_mission('next');
 reset role;
 assert (select count(*) from aa_private.fm_questions where family_id=f and week=monday and actor_id=u)=1;
end $test$;
select 'PASS previous-match and previous-week novelty, resume, catalog snapshots, frozen weekly explanations and ACL' as result;
rollback;
