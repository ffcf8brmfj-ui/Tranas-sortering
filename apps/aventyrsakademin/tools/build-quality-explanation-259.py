"""Generate explanation-only overlays for local question selection.
The pinned historical source JSONs and old snapshots stay unchanged."""
import json,pathlib,re
ROOT=pathlib.Path(__file__).resolve().parents[1]
review=json.loads((ROOT/'tools/quality-explanation-review-259.json').read_text())
rows=review['edits']; indexes={}
for file in {r['source'] for r in rows}:
    src=json.loads((ROOT/file).read_text())
    indexes[file]={q['id']:q for q in src['authored']} if 'authored' in src else {q['id']:q for s in src['subjects'].values() for b in s['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
for row in rows:
    old=indexes[row['source']][row['id']]
    assert (old['question'],old['answer'],old['explanation'])==(row['question'],row['answer'],row['oldExplanation']),row['id']
assert len({r['id'] for r in rows})==len(rows)
audit=json.loads((ROOT/'tools/quality-audit-259.json').read_text())
flagged={i for g in [*audit['source_groups'].values(),*audit['authored_groups'].values()] for i in g['flag_ids'].get('short_explanation',[])}
assert len(flagged)==177 and flagged<={r['id'] for r in rows}
data={r['id']:[r['question'],r['answer'],r['oldExplanation'],r['newExplanation']] for r in rows}
block='// BEGIN GENERATED QUALITY EXPLANATIONS 2.59\nconst explanationReview259='+json.dumps(data,ensure_ascii=False,separators=(',',':'))+';\nfunction reviewedExplanation259(q){const r=explanationReview259[q.id];return r&&r[0]===q.question&&r[1]===q.answer&&r[2]===q.explanation?{...q,explanation:r[3]}:q}\n// END GENERATED QUALITY EXPLANATIONS 2.59'
for file,anchor in [('index.html','function normalizeQuestionBank(bank){'),('millionaire-engine.js','function buildPool(cat,bank,grade){')]:
    p=ROOT/file;text=p.read_text()
    if '// BEGIN GENERATED QUALITY EXPLANATIONS 2.59' in text:
        text=re.sub(r'// BEGIN GENERATED QUALITY EXPLANATIONS 2\.59\n.*?// END GENERATED QUALITY EXPLANATIONS 2\.59',lambda _:block,text,flags=re.S)
    else:
        assert anchor in text
        text=text.replace(anchor,block+'\n'+anchor,1)
    p.write_text(text)
print('Overlay generated from',len(rows),'verified source records; original banks untouched')
