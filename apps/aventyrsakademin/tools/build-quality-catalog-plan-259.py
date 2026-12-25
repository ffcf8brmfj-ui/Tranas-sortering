"""Plan exact replacement references for the local and server game catalogs, preserving old snapshots."""
import json,pathlib,hashlib,collections
root=pathlib.Path(__file__).resolve().parents[1]
def load(f): return json.loads((root/f).read_text())
cat=load('millionaire-catalog-v1.json')
m=load('tools/quality-math-replacements-259.json')['edits']
replacements={r['replaces']:r for r in load('tools/quality-distractor-review-259.json')['edits']+m+load('tools/quality-fact-review-259.json')['edits']}
src={q['id']:q for f in ['question-bank-teacher-review-v1.json','adult-question-bank-v1.json'] for v in load(f)['subjects'].values() for b in v['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
family=set()
for grade in (3,5,6):
 for subject,items in cat['profiles'][str(grade)].items():
  seen=set()
  for tier in range(1,6):
   count=0
   for i,t,g in sorted((x for x in items if x[1]==tier),key=lambda x:hashlib.sha256(('fm257'+str(grade)+x[0]).encode()).hexdigest()):
    if g in seen:continue
    seen.add(g);family.add((grade,i));count+=1
    if count==12:break
rows=[]
for grade,subjects in cat['profiles'].items():
 for subject,items in subjects.items():
  for i,t,g in items:
   if i not in replacements:continue
   r=replacements[i];q=src[i]
   assert r['grade']==int(grade)
   rows.append(dict(grade=int(grade),subject=subject,oldId=i,newId=r['newId'],tier=t,oldGroup=g,newGroup='r259-'+hashlib.sha256(r['question'].encode()).hexdigest()[:16] if r in m else g,oldPrompt=q['question'],oldAnswer=q['answer'],oldOptions=q['options'],newPrompt=r['question'],newAnswer=r['answer'],newOptions=r['options'],family=int(grade)==20 or (int(grade),i) in family,duel=int(grade)==20,millionaireServer=int(grade)==20))
assert len(rows)==len(replacements)==140
print(json.dumps({'status':'Replacement plan, not deployed; all snapshots must remain valid','counts':{'client':len(rows),'family':sum(r['family'] for r in rows),'duel':sum(r['duel'] for r in rows),'millionaireServer':sum(r['millionaireServer'] for r in rows)},'rows':rows},ensure_ascii=False,indent=2))
