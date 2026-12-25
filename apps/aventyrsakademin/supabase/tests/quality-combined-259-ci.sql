-- Disposable integration test after all earlier test transactions rolled back.
begin;
create table aa_league.questions(id text primary key,level_id text not null,answer text not null,options text[] not null,
 variant_of text references aa_league.questions(id),review_kind text);
create table aa_league.weekly_pool(id text primary key,subject text not null,prompt text not null,options text[] not null,answer text not null,explanation text not null);
create table aa_league.weekly_rounds(week date primary key,question_ids text[] not null);
\i /tmp/aa259-combined-fixture.sql
insert into aa_league.weekly_rounds values('2026-12-21',aa_league.weekly_question_ids('2026-12-21'));
\ir quality-child-catalog-fixture-259-ci.sql
\ir ../../tools/quality-wallet-fixture-259.sql
create temporary table before_weekly_combined as select * from aa_league.weekly_rounds;
create temporary table before_child_combined as select * from aa_private.aa_question_catalog;
create temporary table before_league_combined as select * from aa_league.questions;
create temporary table before_wallet_combined as select * from aa_private.aa_star_transactions;
create temporary table before_family_questions as select * from aa_private.fm_questions;
create temporary table before_duel_questions as select * from aa_league.duel_questions;
create temporary table before_rpc_combined as select oid,proacl,prosecdef,proconfig from pg_proc where oid in ('aa_league.duel_pick(uuid,integer,integer,text)'::regprocedure,'aa_private.fm_api(text,jsonb)'::regprocedure,'aa_league.weekly_question_ids(date)'::regprocedure,'aa_private.aa_claim_diagnostic(text,text,text,jsonb)'::regprocedure);
\ir ../../tools/quality-combined-259.sql
do $test$
begin
 assert not exists((select * from before_weekly_combined) except (select * from aa_league.weekly_rounds));
 assert not exists((select * from before_child_combined) except (select * from aa_private.aa_question_catalog));
 assert not exists((select * from before_league_combined) except (select * from aa_league.questions));
 assert not exists((select * from before_wallet_combined) except (select * from aa_private.aa_star_transactions));
 assert not exists((select * from before_family_questions) except (select * from aa_private.fm_questions));
 assert not exists((select * from before_duel_questions) except (select * from aa_league.duel_questions));
 assert not exists(select 1 from before_rpc_combined b join pg_proc p using(oid) where b.proacl is distinct from p.proacl or b.prosecdef<>p.prosecdef or b.proconfig is distinct from p.proconfig);
 assert aa_league.weekly_question_ids('2026-12-21')=(select question_ids from before_weekly_combined where week='2026-12-21');
end $test$;
select 'PASS integrated release SQL on exact historical catalogs, unchanged data and ACL, active counts and future week coverage';
rollback;
