"""Generate local alias groups from reviewed math definition duplicates."""
import json,re,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
audit=json.loads((root/'tools/quality-audit-259.json').read_text())
bank=json.loads((root/'question-bank-teacher-review-v1.json').read_text())
src={q['id']:(s,b['grade'],q) for s,v in bank['subjects'].items() for b in v['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
aliases={}
for key,entry in audit['source_groups'].items():
 for ids in entry['concept_candidate_ids']:
  rows=[src[x] for x in ids]
  assert len({(s,g,q['answer']) for s,g,q in rows})==1 and rows[0][0]=='matte',key
  for i in ids:
   assert i not in aliases
   aliases[i]=ids[0]
assert len(aliases)==160 and len(set(aliases.values()))==29
p=root/'millionaire-engine.js';s=p.read_text()
block='// BEGIN GENERATED CONCEPT ALIASES 2.59\nconst reviewedConceptAliases259='+json.dumps(aliases,ensure_ascii=False,separators=(',',':'))+';\n// END GENERATED CONCEPT ALIASES 2.59'
if '// BEGIN GENERATED CONCEPT ALIASES 2.59' in s:
 s=re.sub(r'// BEGIN GENERATED CONCEPT ALIASES 2\.59\n.*?// END GENERATED CONCEPT ALIASES 2\.59',lambda _:block,s,flags=re.S)
else:
 s=s.replace('function buildPool(cat,bank,grade){',block+'\nfunction buildPool(cat,bank,grade){',1)
p.write_text(s)
