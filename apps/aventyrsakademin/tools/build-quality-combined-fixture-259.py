"""Reconstruct legacy league and weekly tables from committed migrations for integrated CI."""
import pathlib,re
root=pathlib.Path(__file__).resolve().parents[1]
seen={'questions':set(),'weekly_pool':set()}
for f in sorted((root/'supabase/migrations').glob('*.sql')):
 text=f.read_text()
 for m in re.finditer(r'insert into aa_league\.(questions|weekly_pool)\s*\(([^\n]*?)\)\s*values\s*\n((?:\([^\n]*\n?)+)',text,re.I):
  table,cols,values=m.groups();rows=[]
  for line in values.splitlines():
   ident=re.match(r"\('([^']+)'",line)
   if not ident:continue
   assert ident[1] not in seen[table],(f,ident[1]);seen[table].add(ident[1]);rows.append(line.rstrip(',;'))
  print(f'insert into aa_league.{table}({cols}) values\n'+',\n'.join(rows)+';')
 if 'adult_distractor_clarification_2472' in f.name:
  print(re.search(r'update aa_league\.weekly_pool p set prompt=v.prompt.*?;',text,re.S).group())
assert all(len(v)==1778 for v in seen.values()),{k:len(v) for k,v in seen.items()}
s=(root/'supabase/migrations/20261222192336_aventyrsakademin_adult_review_247.sql').read_text()
print(re.search(r'create or replace function aa_league.weekly_question_ids\(w date\).*?\n\$\$;',s,re.S).group())
print('revoke all on function aa_league.weekly_question_ids(date) from public,anon,authenticated;')
