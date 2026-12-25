"""Extract affected historical rows from committed seed migrations for disposable SQL tests."""
import json,re,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
def load(f): return json.loads((root/f).read_text())
src={q['id']:(s,b['id'],q) for s,v in load('adult-question-bank-v1.json')['subjects'].items() for b in v['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
rows=[r for r in load('tools/quality-distractor-review-259.json')['edits'] if r['grade']==20]
ids={r['replaces'] for r in rows}|{src[r['replaces']][2].get('variantOf') or r['replaces'] for r in rows}
seen={'questions':set(),'weekly_pool':set()}
for f in sorted((root/'supabase/migrations').glob('*.sql')):
 for m in re.finditer(r'insert into aa_league\.(questions|weekly_pool)\s*\(([^\n]*?)\)\s*values\s*\n((?:\([^\n]*\n?)+)',f.read_text(),re.I):
  table,cols,values=m.groups()
  for line in values.splitlines():
   ident=re.match(r"\('([^']+)'",line)
   if not ident or ident[1] not in ids:continue
   assert ident[1] not in seen[table],(f,ident[1]);seen[table].add(ident[1])
   print(f'insert into aa_league.{table}({cols}) values '+line.rstrip(',;')+';')
assert all(v==ids for v in seen.values()),seen
