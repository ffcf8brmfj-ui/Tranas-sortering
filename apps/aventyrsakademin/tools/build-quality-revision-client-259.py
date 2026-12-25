"""Generate client overlay from exact, reviewed source replacements; keep raw banks immutable."""
import json,pathlib,hashlib
root=pathlib.Path(__file__).resolve().parents[1]
def load(f):return json.loads((root/f).read_text())
src={q['id']:(s,b['grade'],q) for f in ['question-bank-teacher-review-v1.json','adult-question-bank-v1.json'] for s,v in load(f)['subjects'].items() for b in v['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
exps={r['id']:r for r in load('tools/quality-explanation-review-259.json')['edits']}
diff={r['id']:r for r in load('tools/quality-difficulty-review-259.json')['rows']}
plans={r['oldId']:r for r in load('tools/quality-catalog-plan-259.json')['rows']}
out={}
for f in ['quality-distractor-review-259.json','quality-math-replacements-259.json','quality-fact-review-259.json']:
 for r in load('tools/'+f)['edits']:
  i=r['replaces'];s,g,q=src[i];assert (s,g)==(r['subject'],r['grade'])
  new={k:r[k] for k in ['question','answer','options','correctIndex','explanation']}
  new['id']=r['newId'];new['source']='reviewed-replacement-draft-2.59'
  if g==20:new['variantOf']=q.get('variantOf') or q['id']
  if 'difficulty' in r:new['difficulty']=r['difficulty']
  elif i in diff:new['difficulty']=diff[i]['difficulty']
  p=exps.get(i)
  if p and (new['question'],new['answer'],new['explanation'])==(p['question'],p['answer'],p['oldExplanation']):new['explanation']=p['newExplanation']
  out[i]=dict(subject=s,grade=g,old=[q['question'],q['answer'],q['options']],new=new,group=plans[i]['newGroup'],equivalent=(q['question'],q['answer'])==(new['question'],new['answer']))
assert len(out)==140
template=(root/'tools/quality-revision-client-template-259.js').read_text()
assert template.count('/*REPLACEMENTS*/')==1
print(template.replace('/*REPLACEMENTS*/',json.dumps(out,ensure_ascii=False,separators=(',',':'))),end='')
