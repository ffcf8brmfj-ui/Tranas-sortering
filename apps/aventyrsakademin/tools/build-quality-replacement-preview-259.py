"""Generate disposable active-bank/catalog previews of reviewed replacements.
This is NOT a deployed revision. Historical JSONs remain byte-for-byte unchanged.
The archive is necessary for restoring older snapshots/repetition/receipts.
"""
import json,pathlib,copy,argparse,hashlib
root=pathlib.Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--out',required=True,type=pathlib.Path)
args=parser.parse_args();out=args.out.resolve()
assert out!=root and root not in out.parents,'Preview must be outside the app directory'
out.mkdir(parents=True,exist_ok=True)
def load(name):return json.loads((root/name).read_text())
d=load('tools/quality-distractor-review-259.json')['edits'];m=load('tools/quality-math-replacements-259.json')['edits']
explanations={r['id']:r for r in load('tools/quality-explanation-review-259.json')['edits']}
f=load('tools/quality-fact-review-259.json')['edits']
byold={r['replaces']:r for r in d+m+f};archive={};replacement_by_id={}
assert len(byold)==140
for name in ['question-bank-teacher-review-v1.json','adult-question-bank-v1.json']:
 bank=load(name)
 for sid,subject in bank['subjects'].items():
  for block in subject['blocks']:
   for questions in [block['practiceQuestions'],block['diagnostic']['questions'],block.get('practiceAlternatives',[])]:
    for i,old in enumerate(questions):
     if old['id'] not in byold:continue
     r=byold[old['id']];assert (sid,block['grade'])==(r['subject'],r['grade'])
     assert old['id'] not in archive
     archive[old['id']]=copy.deepcopy(old)
     q=copy.deepcopy(old)
     q.update({k:r[k] for k in ['question','answer','options','correctIndex','explanation']})
     q['id']=r['newId'];q['source']='reviewed-replacement-draft-2.59'
     if 'difficulty' in r:q['difficulty']=r['difficulty']
     if block['grade']==20:q['variantOf']=old.get('variantOf') or old['id']
     # If prompt and answer stay identical, carry over the already reviewed explanation.
     e=explanations.get(old['id'])
     if e and (q['question'],q['answer'],q['explanation'])==(e['question'],e['answer'],e['oldExplanation']):
      q['explanation']=e['newExplanation']
     replacement_by_id[old['id']]=q;questions[i]=q
 (out/name).write_text(json.dumps(bank,ensure_ascii=False,separators=(',',':'))+'\n')
assert len(archive)==140
cat=load('millionaire-catalog-v1.json');mapped=0
for g,subjects in cat['profiles'].items():
 for sid,items in subjects.items():
  for item in items:
   q=replacement_by_id.get(item[0])
   if not q:continue
   r=byold[item[0]]
   assert r['grade']==int(g) and r['subject']==sid
   item[0]=q['id']
   # Revised math tasks retain the curricular topic but are new conceptual tasks.
   if r in m:item[2]='r259-'+hashlib.sha256(q['question'].encode()).hexdigest()[:16]
   mapped+=1
(out/'millionaire-catalog-v1.json').write_text(json.dumps(cat,ensure_ascii=False,separators=(',',':'))+'\n')
(out/'legacy-question-archive-259.json').write_text(json.dumps(archive,ensure_ascii=False,separators=(',',':'))+'\n')
print('Preview:',len(archive),'new active IDs,',mapped,'catalog references, all originals archived; not deployed')
