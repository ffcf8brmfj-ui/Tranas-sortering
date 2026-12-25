-- Only disposable CI. Source fixture from exact old committed migrations, no real users.
begin;
\ir quality-child-catalog-fixture-259-ci.sql
create temporary table historical_catalog as select * from aa_private.aa_question_catalog;
create temporary table historical_rules as select * from aa_private.aa_checkpoint_question_rules;
create temporary table historical_checkpoints as select * from aa_private.aa_diagnostic_checkpoints;
\ir ../../tools/quality-child-revision-259.sql
do $test$
begin
 assert (select count(*) from quality_child_edits_259)=172;
 assert not exists((select * from historical_catalog) except (select * from aa_private.aa_question_catalog where revision='2.36'));
 assert not exists((select * from historical_rules) except (select * from aa_private.aa_checkpoint_question_rules where revision='2.36'));
 assert not exists((select * from historical_checkpoints) except (select * from aa_private.aa_diagnostic_checkpoints where revision='2.36'));
 assert (select count(*) from aa_private.aa_question_catalog where revision='2.59' and grade=3 and subject='matte')=658;
 assert (select count(*) from aa_private.aa_question_catalog where revision='2.59' and grade=5 and subject='matte')=658;
 assert not exists((select question_id,text_key,answer,options from aa_private.aa_question_catalog where revision='2.59' and grade=3 and subject='matte') except (select question_id,text_key,answer,options from aa_private.aa_question_catalog where revision='2.59' and grade=5 and subject='matte'));
 assert not exists((select question_id,text_key,answer,options from aa_private.aa_question_catalog where revision='2.59' and grade=5 and subject='matte') except (select question_id,text_key,answer,options from aa_private.aa_question_catalog where revision='2.59' and grade=3 and subject='matte'));
 assert (select count(distinct new_id) from quality_child_edits_259)=132;
end $test$;
select 'PASS isolated additive child revision: old rows unchanged, 132 new IDs / 172 grade mappings, same checkpoint counts and 3/5 mirror' as result;
\ir quality-wallet-revisions-259-ci.sql
rollback;
