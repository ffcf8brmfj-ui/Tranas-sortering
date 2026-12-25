-- Only reusable disposable test catalog, no transactions.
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
