"""Generate an additive child-wallet revision draft, never modifying 2.36/2.46."""
import json,re,unicodedata,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
def load(f): return json.loads((root/f).read_text())
bank=load('question-bank-teacher-review-v1.json')
src={q['id']:q for s in bank['subjects'].values() for b in s['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
rows=[r for r in load('tools/quality-distractor-review-259.json')['edits']+load('tools/quality-math-replacements-259.json')['edits']+load('tools/quality-fact-review-259.json')['edits'] if r['grade']!=20]
def key(s):return re.sub(r'[^\w]+',' ',unicodedata.normalize('NFKC',s).lower().replace('_',' ').replace('”',"'").replace('“',"'").replace('‘',"'").replace('’',"'")).strip()
def lit(s):return "'"+s.replace("'","''")+"'"
def arr(xs):return 'array['+','.join(map(lit,xs))+']'
vals=[]
for r in rows:
 for effective_grade in ([3,5] if r['subject']=='matte' and r['grade'] in [3,5] else [r['grade']]):
  old=src[r['replaces']]
  vals.append('('+','.join([lit(r['subject']),str(effective_grade),lit(r['replaces']),lit(r['newId']),lit(key(old['question'])),lit(old['answer']),arr(old['options']),lit(key(r['question'])),lit(r['answer']),arr(r['options'])])+')')
assert len(rows)==132 and len(vals)==172
print("""-- 2.59 draft child-wallet revision. Execute only after CI and compatible client release preparation.
-- Must run inside a single transaction. 2.36 and 2.46 stay immutable.
create temporary table quality_child_edits_259(
 subject text,grade smallint,old_id text,new_id text,old_key text,old_answer text,old_options text[],new_key text,new_answer text,new_options text[],
 primary key(subject,grade,old_id),unique(subject,grade,new_id)
) on commit drop;
insert into quality_child_edits_259 values""")
print(',\n'.join(vals)+';')
print("""
do $guard$
begin
 if exists(select 1 from aa_private.aa_question_catalog where revision='2.59') or exists(select 1 from aa_private.aa_diagnostic_checkpoints where revision='2.59') then raise exception 'Revision 2.59 already exists';end if;
 if exists(select 1 from quality_child_edits_259 e left join aa_private.aa_question_catalog q on q.revision='2.36' and (q.subject,q.grade,q.question_id)=(e.subject,e.grade,e.old_id)
  where q.question_id is null or (q.text_key,q.answer,q.options) is distinct from (e.old_key,e.old_answer,e.old_options)) then raise exception 'Historical source mismatch';end if;
 if exists(select 1 from quality_child_edits_259 e where not exists(select 1 from aa_private.aa_checkpoint_question_rules r where r.revision='2.36' and (r.subject,r.grade,r.question_id)=(e.subject,e.grade,e.old_id))) then raise exception 'Unscoped source question';end if;
end $guard$;
insert into aa_private.aa_diagnostic_checkpoints(revision,subject,grade,checkpoint_id,level_number)
select '2.59',c.subject,c.grade,c.checkpoint_id,c.level_number from aa_private.aa_diagnostic_checkpoints c
where c.revision='2.36' and exists(select 1 from quality_child_edits_259 e where (e.subject,e.grade)=(c.subject,c.grade));
insert into aa_private.aa_question_catalog(revision,subject,grade,question_id,text_key,answer,options)
select '2.59',q.subject,q.grade,coalesce(e.new_id,q.question_id),coalesce(e.new_key,q.text_key),coalesce(e.new_answer,q.answer),coalesce(e.new_options,q.options)
from aa_private.aa_question_catalog q left join quality_child_edits_259 e on (e.subject,e.grade,e.old_id)=(q.subject,q.grade,q.question_id)
where q.revision='2.36' and exists(select 1 from quality_child_edits_259 x where (x.subject,x.grade)=(q.subject,q.grade));
insert into aa_private.aa_checkpoint_question_rules(revision,subject,grade,checkpoint_id,question_id)
select '2.59',r.subject,r.grade,r.checkpoint_id,coalesce(e.new_id,r.question_id)
from aa_private.aa_checkpoint_question_rules r left join quality_child_edits_259 e on (e.subject,e.grade,e.old_id)=(r.subject,r.grade,r.question_id)
where r.revision='2.36' and exists(select 1 from quality_child_edits_259 x where (x.subject,x.grade)=(r.subject,r.grade));
do $guard$
begin
 if exists(select 1 from quality_child_edits_259 e where not exists(select 1 from aa_private.aa_question_catalog q where q.revision='2.59' and (q.subject,q.grade,q.question_id)=(e.subject,e.grade,e.new_id))) then raise exception 'Missing replacement';end if;
 if exists(select 1 from quality_child_edits_259 e join aa_private.aa_question_catalog q on q.revision='2.59' and (q.subject,q.grade,q.question_id)=(e.subject,e.grade,e.old_id)) then raise exception 'Old question remains active in new revision';end if;
 if exists(select 1 from (select distinct subject,grade from quality_child_edits_259) e where
  (select count(*) from aa_private.aa_question_catalog q where q.revision='2.36' and (q.subject,q.grade)=(e.subject,e.grade))<>
  (select count(*) from aa_private.aa_question_catalog q where q.revision='2.59' and (q.subject,q.grade)=(e.subject,e.grade))
  or (select count(*) from aa_private.aa_checkpoint_question_rules r where r.revision='2.36' and (r.subject,r.grade)=(e.subject,e.grade))<>
  (select count(*) from aa_private.aa_checkpoint_question_rules r where r.revision='2.59' and (r.subject,r.grade)=(e.subject,e.grade))) then raise exception 'Question/rule count changed';end if;
end $guard$;""")
