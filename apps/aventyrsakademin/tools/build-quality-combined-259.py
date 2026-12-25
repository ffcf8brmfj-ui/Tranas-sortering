"""Generate ordered atomic release draft; no writes to real user tables."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]
print("""-- 2.59 release candidate: execute atomically only after release gate.
do $preflight$
begin
 if md5((select prosrc from pg_proc where oid='aa_league.duel_pick(uuid,integer,integer,text)'::regprocedure))<>'0d65cc1f531219c0172ae3636241d02e'
 or md5((select prosrc from pg_proc where oid='aa_private.fm_api(text,jsonb)'::regprocedure))<>'39a3af65887f666f605bc4fdeccd0b85'
 or md5((select prosrc from pg_proc where oid='aa_league.weekly_question_ids(date)'::regprocedure))<>'8dbf093fd148cdf89d5d982f80b1b54f'
 or md5((select prosrc from pg_proc where oid='aa_private.aa_claim_diagnostic(text,text,text,jsonb)'::regprocedure))<>'ba2abcb11db59c2cf17825784625f79c'
 then raise exception 'Unexpected pre-release RPC version';end if;
 if (select count(*) from aa_league.questions)<>1778 or (select count(*) from aa_league.weekly_pool)<>1778
 or (select count(*) from aa_league.duel_catalog)<>1628 or (select count(*) from aa_league.millionaire_catalog)<>1628
 or (select count(*) from aa_private.fm_catalog)<>3530 then raise exception 'Unexpected pre-release catalog size';end if;
end $preflight$;""")
for name in ['quality-server-259.sql','quality-child-revision-259.sql','quality-adult-revision-259.sql','quality-game-revision-259.sql','quality-group-rotation-259.sql']:
 print((root/'tools'/name).read_text())
print("""
do $postflight$
begin
 if (select count(*) from aa_league.questions)<>1786 or (select count(*) from aa_league.weekly_pool)<>1786
 or (select count(*) from aa_league.duel_catalog where active)<>1628 or (select count(*) from aa_league.millionaire_catalog)<>1636
 or (select count(*) from aa_private.fm_catalog where active)<>3530 then raise exception 'Unexpected post-release catalog size';end if;
 if (select count(*) from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id join aa_league.duel_catalog d on d.source_id=p.id and d.active and d.subject=p.subject
 where not exists(select from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement')
 and not exists(select from aa_league.quality_superseded_259 x where x.old_id=q.id))<>1388 then raise exception 'Active weekly catalog lost coverage';end if;
 if exists(select from generate_series(date '2026-12-28',date '2027-12-27',interval '7 days') w where cardinality(aa_league.weekly_question_ids(w::date)) is distinct from 10) then raise exception 'Weekly selection incomplete';end if;
 if has_table_privilege('authenticated','aa_league.quality_superseded_259','select') or has_table_privilege('authenticated','aa_private.fm_concept_alias_259','select')
 or has_function_privilege('authenticated','aa_league.weekly_question_ids(date)','execute') then raise exception 'Unexpected public grants';end if;
end $postflight$;
""")
