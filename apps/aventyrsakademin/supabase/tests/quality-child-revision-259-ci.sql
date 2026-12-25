-- Only disposable CI. Source fixture from exact old committed migrations, no real users.
begin;
create table aa_private.aa_diagnostic_checkpoints(
 revision text not null,subject text not null,grade smallint not null,checkpoint_id text not null,level_number smallint not null,
 primary key(revision,subject,grade,checkpoint_id));
create table aa_private.aa_question_catalog(
 revision text not null,subject text not null,grade smallint not null,question_id text not null,text_key text not null,answer text not null,
 options text[] not null check(cardinality(options)=4 and answer=any(options)),primary key(revision,subject,grade,question_id));
create table aa_private.aa_checkpoint_question_rules(
 revision text not null,subject text not null,grade smallint not null,checkpoint_id text not null,question_id text not null,
 primary key(revision,subject,grade,checkpoint_id,question_id),
 foreign key(revision,subject,grade,checkpoint_id) references aa_private.aa_diagnostic_checkpoints,
 foreign key(revision,subject,grade,question_id) references aa_private.aa_question_catalog);
\ir ../migrations/20261222062337_aventyrsakademin_catalog_236_part_1.sql
\ir ../migrations/20261222062340_aventyrsakademin_catalog_236_part_2.sql
\ir ../migrations/20261222062343_aventyrsakademin_catalog_236_part_3.sql
\ir ../migrations/20261222062346_aventyrsakademin_catalog_236_part_4.sql
\ir ../migrations/20261222062350_aventyrsakademin_catalog_236_part_5.sql
\ir ../migrations/20261222062552_aventyrsakademin_checkpoint_rules_236_part_1.sql
\ir ../migrations/20261222062555_aventyrsakademin_checkpoint_rules_236_part_2.sql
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
