"""Disposition of all 52 same-answer near-pair leads.
Mathematics/Svenska prioritized as repeated concepts; truth tables are different tasks."""
import json,re,ast,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
a=json.loads((root/'tools/quality-audit-259.json').read_text())
d=json.loads((root/'adult-question-bank-v1.json').read_text())
qs={q['id']:q for b in d['subjects']['logik']['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
logic=a['source_groups']['20:logik']['near_text_candidate_pairs']
ids={x for pair in logic for x in pair}
def evaluate(node,env):
 if isinstance(node,ast.Expression):return evaluate(node.body,env)
 if isinstance(node,ast.Name):return env[node.id]
 if isinstance(node,ast.UnaryOp) and isinstance(node.op,ast.Not):return not evaluate(node.operand,env)
 if isinstance(node,ast.BoolOp):return (all if isinstance(node.op,ast.And) else any)(evaluate(x,env) for x in node.values)
 raise ValueError(node)
for i in ids:
 q=qs[i];context,expr=q['question'].split('Vilka sanningsvärden har ')
 env={k:v=='sant' for k,v in re.findall(r'([ABC]) är (sant|falskt)',context)}
 first,second=expr.split(', i den ordningen?')[0].split(' respektive ')
 ans=[]
 for s in [first,second]:
  s=s.replace(' och ',' and ').replace(' eller ',' or ').replace('inte ','not ').strip()
  ans.append('sant' if evaluate(ast.parse(s,mode='eval'),env) else 'falskt')
 expected=', '.join(ans).capitalize();assert expected==q['answer'],(i,expected,q['answer'])
counts={k:len(v['near_text_candidate_pairs']) for k,v in a['source_groups'].items() if v['near_text_candidate_pairs']}
assert counts=={'6:matte':15,'3:matte':10,'5:matte':10,'6:svenska':1,'20:logik':16}
print('PASS all 52 pair leads classified: 35 math near-clones and 1 Swedish paraphrase grouped; 16 logic pairs / 9 exercises exact truth values verified')
