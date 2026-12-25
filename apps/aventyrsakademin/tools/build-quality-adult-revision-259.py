"""Generate additive league and weekly SQL draft, preserving legacy base IDs and frozen rounds."""
import json,re,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
def load(f):return json.loads((root/f).read_text())
def lit(s):return "'"+s.replace("'","''")+"'"
def arr(xs):return 'array['+','.join(map(lit,xs))+']'
src={q['id']:(s,b['id'],q) for s,v in load('adult-question-bank-v1.json')['subjects'].items() for b in v['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
rows=[r for r in load('tools/quality-distractor-review-259.json')['edits'] if r['grade']==20]
assert len(rows)==8
print("""-- Draft only; one transaction, review before applying.
create table aa_league.quality_superseded_259(
 old_id text primary key references aa_league.questions(id),
 new_id text not null unique references aa_league.questions(id)
);
alter table aa_league.quality_superseded_259 enable row level security;
revoke all on aa_league.quality_superseded_259 from public,anon,authenticated;
create temporary table quality_adult_edits_259(
 old_id text primary key,new_id text unique,level_id text,base_id text,subject text,
 prompt text,old_answer text,old_options text[],new_options text[],explanation text
) on commit drop;
insert into quality_adult_edits_259 values""")
values=[]
for r in rows:
 s,l,q=src[r['replaces']]
 assert s==r['subject'] and q['answer']==r['answer'] and q['options']==r['oldOptions']
 values.append('('+','.join([lit(r['replaces']),lit(r['newId']),lit(l),lit(q.get('variantOf') or q['id']),lit(s),lit(q['question']),lit(q['answer']),arr(q['options']),arr(r['options']),lit(r['explanation'])])+')')
print(',\n'.join(values)+';')
print("""
do $guard$
begin
 if exists(select from quality_adult_edits_259 e left join aa_league.questions q on q.id=e.old_id
  left join aa_league.questions base on base.id=e.base_id
  left join aa_league.weekly_pool p on p.id=e.old_id
  where q.id is null or base.id is null or base.variant_of is not null or p.id is null
  or (q.level_id,coalesce(q.variant_of,q.id),q.answer,q.options,p.subject,p.prompt,p.answer,p.options)
   is distinct from (e.level_id,e.base_id,e.old_answer,e.old_options,e.subject,e.prompt,e.old_answer,e.old_options))
 then raise exception 'Historical league/weekly source mismatch';end if;
 if exists(select from quality_adult_edits_259 e join aa_league.questions r on r.variant_of=e.old_id and r.review_kind='replacement') then raise exception 'Source already superseded';end if;
end $guard$;
insert into aa_league.questions(id,level_id,answer,options,variant_of,review_kind)
select e.new_id,e.level_id,e.old_answer,e.new_options,e.base_id,coalesce(q.review_kind,'replacement')
from quality_adult_edits_259 e join aa_league.questions q on q.id=e.old_id;
insert into aa_league.weekly_pool(id,subject,prompt,options,answer,explanation)
select new_id,subject,prompt,new_options,old_answer,explanation from quality_adult_edits_259;
insert into aa_league.quality_superseded_259(old_id,new_id)
select old_id,new_id from quality_adult_edits_259;""")
s=(root/'supabase/migrations/20261222192336_aventyrsakademin_adult_review_247.sql').read_text()
fn=re.search(r'create or replace function aa_league.weekly_question_ids\(w date\).*?\n\$\$;',s,re.S).group()
old="where not exists(select 1 from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement')"
assert old in fn
fn=fn.replace(old,old+"\n  and not exists(select 1 from aa_league.quality_superseded_259 x where x.old_id=q.id)")
print(fn)
