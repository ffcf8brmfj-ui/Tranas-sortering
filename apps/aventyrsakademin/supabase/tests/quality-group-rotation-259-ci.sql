-- Only disposable CI, called inside game-catalog revision transaction.
-- Reconstruct the active weekly pool from full original duel fixture and replacement rows.
create table aa_league.questions(id text primary key,variant_of text,review_kind text);
create table aa_league.weekly_pool(id text primary key,subject text not null);
create table aa_league.weekly_rounds(week date primary key,question_ids text[] not null);
create table aa_league.quality_superseded_259(old_id text primary key,new_id text not null);
insert into aa_league.questions(id) select source_id from aa_league.duel_catalog where source_id like 'adult-%';
insert into aa_league.weekly_pool(id,subject) select source_id,subject from aa_league.duel_catalog where source_id like 'adult-%';
insert into aa_league.quality_superseded_259 select old_id,new_id from quality_game_edits_259 where adult;
update aa_league.questions q set variant_of=x.old_id,review_kind='variant' from aa_league.quality_superseded_259 x where q.id=x.new_id;
create function aa_league.weekly_question_ids(w date) returns text[] language sql stable set search_path='' as $$select array[]::text[]$$;
revoke all on function aa_league.weekly_question_ids(date) from public,anon,authenticated;
insert into aa_league.weekly_rounds values('2026-12-28',array['adult-historia-04-q01-a47']);
\ir ../../tools/quality-group-rotation-259.sql
do $test$
declare c record; picked int; unique_groups int; max_groups int;
begin
 assert aa_league.weekly_question_ids('2026-12-28')=array['adult-historia-04-q01-a47'];
 assert not exists(select from generate_series(date '2027-01-04',date '2027-12-27',interval '7 days') w where cardinality(aa_league.weekly_question_ids(w::date))<>10);
 assert not exists(select from generate_series(date '2027-01-04',date '2027-12-27',interval '7 days') w cross join lateral unnest(aa_league.weekly_question_ids(w::date)) p(id) join aa_league.quality_superseded_259 x on x.old_id=p.id);
 -- Unfreeze only this synthetic row and assert a complete concept cycle per subject, no premature repetition.
 delete from aa_league.weekly_rounds where week='2026-12-28';
 select max(n) into max_groups from (select count(distinct d.family_key) n from aa_league.duel_catalog d join aa_league.weekly_pool p on p.id=d.source_id where d.active group by d.subject) q;
 create temporary table checked_weeks as select i,d.subject,d.family_key from generate_series(0,max_groups-1) i cross join lateral unnest(aa_league.weekly_question_ids(date '2026-12-28'+i*7)) p(id) join aa_league.duel_catalog d on d.source_id=p.id;
 for c in select d.subject,count(distinct d.family_key) n from aa_league.duel_catalog d join aa_league.weekly_pool p on p.id=d.source_id where d.active group by d.subject loop
  select count(*),count(distinct d.family_key) into picked,unique_groups from checked_weeks w where w.subject=c.subject and w.i<c.n;
  assert picked=c.n and unique_groups=c.n;
 end loop;
 assert not has_function_privilege('authenticated','aa_league.weekly_question_ids(date)','execute');
 assert not has_function_privilege('authenticated','aa_private.fm_concept_259(smallint,text,text)','execute');
 assert not has_table_privilege('authenticated','aa_private.fm_concept_alias_259','select');
 assert exists(select from aa_private.fm_concept_alias_259 a join aa_private.fm_catalog f on f.grade=a.grade and f.subject=a.subject and f.family_key=a.raw_key);
 assert not exists(select from aa_private.fm_concept_alias_259 a where aa_private.fm_concept_259(a.grade,a.subject,a.raw_key)<>a.concept_key);
end $test$;
select 'PASS full weekly subject concept cycles, frozen week, retired IDs, family canonical aliases and ACL';
