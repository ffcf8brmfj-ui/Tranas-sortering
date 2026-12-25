"""Validate reviewed candidate edits; their publication still requires catalog migration."""
import json,pathlib,collections
root=pathlib.Path(__file__).resolve().parents[1]
src={}
for fname in ['question-bank-teacher-review-v1.json','adult-question-bank-v1.json']:
 d=json.loads((root/fname).read_text())
 for sid,v in d['subjects'].items():
  for b in v['blocks']:
   for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[]):
    src[q['id']]=(sid,b['grade'],q)
ids=set()
old_text={q['question'].strip().casefold() for _,_,q in src.values()}
def validate(r):
 assert r['replaces'] in src
 s,g,q=src[r['replaces']]
 assert (s,g)==(r['subject'],r['grade'])
 assert r['newId'] not in src and r['newId'] not in ids and r['newId']==r['replaces']+'-r259'
 ids.add(r['newId'])
 assert len(r['options'])==len(set(r['options']))==4 and all(x.strip() for x in r['options'])
 assert r['options'][r['correctIndex']]==r['answer']
 assert r['explanation'].strip()
 return q
d=json.loads((root/'tools/quality-distractor-review-259.json').read_text())['edits']
for r in d:
 q=validate(r)
 assert r['question']==q['question'] and r['answer']==q['answer'] and r['oldOptions']==q['options']
 assert len(r['answer'])<=1.5*max(map(len,(x for x in r['options'] if x!=r['answer'])))
m=json.loads((root/'tools/quality-math-replacements-259.json').read_text())['edits']
audit=json.loads((root/'tools/quality-audit-259.json').read_text())
length_ids={i for v in [*audit['source_groups'].values(),*audit['authored_groups'].values()] for i in v['flag_ids'].get('long_answer_cue',[])}
assert length_ids=={r['replaces'] for r in d} and len(d)==81
candidate_ids={x for v in audit['source_groups'].values() for group in v['concept_candidate_ids'] for x in group[1:]}
for r in m:
 q=validate(r)
 assert r['replaces'] in candidate_ids and q['answer']==r['concept']
 assert r['question'].strip().casefold() not in old_text
assert len(m)==58 and len({r['question'] for r in m})==38
bygrade=collections.defaultdict(dict)
for r in m:
 assert r['question'] not in bygrade[r['grade']]
 bygrade[r['grade']][r['question']]=(r['answer'],set(r['options']),r['explanation'])
assert bygrade[3]==bygrade[5]
f=json.loads((root/'tools/quality-fact-review-259.json').read_text())['edits']
for r in f:
 q=validate(r)
 assert (r['question'],r['oldAnswer'],r['oldOptions'])==(q['question'],q['answer'],q['options'])
 assert r['answer']!=q['answer']
assert len(f)==1
print('PASS',len(f),'answer correction;',len(d),'distractor revisions;',len(m),'math records / 38 original prompts; 3/5 mirror; new IDs and exact source guards')
