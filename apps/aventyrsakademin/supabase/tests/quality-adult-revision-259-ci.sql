-- Disposable CI, following duel/family scaffolds, no real users.
begin;
create table aa_league.questions(id text primary key,level_id text not null,answer text not null,options text[] not null,
 variant_of text references aa_league.questions(id),review_kind text,
 check((variant_of is null and review_kind is null) or (variant_of is not null and review_kind in('variant','replacement'))));
create table aa_league.weekly_pool(id text primary key,subject text not null,prompt text not null,options text[] not null,answer text not null,explanation text not null);
create table aa_league.weekly_rounds(week date primary key,question_ids text[] not null);
\ir ../../tools/quality-adult-fixture-259.sql
create function aa_league.weekly_question_ids(w date) returns text[] language sql stable set search_path='' as $$select array[]::text[]$$;
revoke all on function aa_league.weekly_question_ids(date) from public,anon,authenticated;
insert into aa_league.weekly_rounds values('2026-12-28',array['adult-historia-04-q01-a47','adult-kemi-04-q01']);
create temporary table historical_adult as select * from aa_league.questions;
create temporary table historical_weekly as select * from aa_league.weekly_pool;
\ir ../../tools/quality-adult-revision-259.sql
do $test$
begin
 assert (select count(*) from aa_league.quality_superseded_259)=8;
 assert not exists((select * from historical_adult) except (select * from aa_league.questions));
 assert not exists((select * from historical_weekly) except (select * from aa_league.weekly_pool));
 assert (select count(*) from aa_league.questions)=(select count(*) from historical_adult)+8;
 assert (select count(*) from aa_league.weekly_pool)=(select count(*) from historical_weekly)+8;
 assert not exists(select from quality_adult_edits_259 e join aa_league.questions q on q.id=e.new_id where coalesce(q.variant_of,q.id)<>e.base_id or q.level_id<>e.level_id);
 assert aa_league.weekly_question_ids('2026-12-28')=array['adult-historia-04-q01-a47','adult-kemi-04-q01'];
 assert not exists(select from generate_series(date '2027-01-04',date '2027-12-27',interval '7 days') w cross join lateral unnest(aa_league.weekly_question_ids(w::date)) p(id) join aa_league.quality_superseded_259 x on x.old_id=p.id);
 assert not exists(select from aa_league.quality_superseded_259 x where not exists(select from generate_series(date '2027-01-04',date '2027-12-27',interval '7 days') w cross join lateral unnest(aa_league.weekly_question_ids(w::date)) p(id) where p.id=x.new_id));
 assert not has_table_privilege('authenticated','aa_league.quality_superseded_259','select');
 assert not has_function_privilege('authenticated','aa_league.weekly_question_ids(date)','execute');
 assert (select relrowsecurity from pg_class where oid='aa_league.quality_superseded_259'::regclass);
end $test$;
select 'PASS eight new canonical league slots, unchanged old rows and frozen week, future rotation, private RLS and ACL';
rollback;
