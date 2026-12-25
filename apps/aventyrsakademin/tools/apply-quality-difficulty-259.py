"""Generate exact-source-guarded metadata overlay, without changing historical IDs."""
import json,re,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
rows=json.loads((root/'tools/quality-difficulty-review-259.json').read_text())['rows']
data={r['id']:[r['question'],r['answer'],r['difficulty']] for r in rows}
assert len(data)==247
block='// BEGIN GENERATED QUALITY DIFFICULTY 2.59\nconst difficultyReview259='+json.dumps(data,ensure_ascii=False,separators=(',',':'))+';\nfunction reviewedDifficulty259(q){const r=difficultyReview259[q.id];return q.difficulty==null&&r&&r[0]===q.question&&r[1]===q.answer?{...q,difficulty:r[2]}:q}\n// END GENERATED QUALITY DIFFICULTY 2.59'
p=root/'index.html';s=p.read_text()
if '// BEGIN GENERATED QUALITY DIFFICULTY 2.59' in s:
 s=re.sub(r'// BEGIN GENERATED QUALITY DIFFICULTY 2\.59\n.*?// END GENERATED QUALITY DIFFICULTY 2\.59',lambda _:block,s,flags=re.S)
else:
 s=s.replace('function normalizeQuestionBank(bank){',block+'\nfunction normalizeQuestionBank(bank){',1)
 s=s.replace('q:reviewedExplanation259(q),block','q:reviewedDifficulty259(reviewedExplanation259(q)),block')
p.write_text(s)
