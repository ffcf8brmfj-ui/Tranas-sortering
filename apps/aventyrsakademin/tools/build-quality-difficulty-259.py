"""Reviewed provisional task-demand metadata and arithmetic audit for unlabelled source records.
No inference from level number, and no claim of empirical difficulty or Lgr22 certification.
"""
import json,pathlib,re, fractions, decimal, collections
root=pathlib.Path(__file__).resolve().parents[1]
def load(f): return json.loads((root/f).read_text())
audit=load('tools/quality-audit-259.json')
ids={i for v in audit['source_groups'].values() for i in v['flag_ids'].get('unknown_difficulty',[])}
bank=load('question-bank-teacher-review-v1.json')
F=fractions.Fraction
def num(s):
 s=s.strip().replace(',','.').replace('−','-')
 if s.endswith('%'): return F(s[:-1].strip())/100
 return F(s.split()[0])
def rounded(v,n):
 return F(round(decimal.Decimal(v.numerator)/decimal.Decimal(v.denominator),n))
def math(q):
 t=q['question']; d=2; reason='en beräkning eller representation'; expected=None
 ns=[int(x) for x in re.findall(r'\d+',t)]
 if re.match(r'(Vad är|Hur mycket är) \d+ [×+−] \d+\?',t):
  a,b=ns
  if '×' in t:expected=F(a*b);d=1 if max(a,b)<=10 else 2
  elif '+' in t:expected=F(a+b);d=1
  else:expected=F(a-b);d=1 if a>=b else 2
  reason='grundläggande räkning' if d==1 else 'utvidgat talområde eller större faktorer'
 elif t.startswith('En resa är'):
  expected=F(ns[0],ns[1]);d=2 if expected.denominator==1 else 3;reason='sträcka delat med tid'
 elif t.startswith('Vad är medelvärdet'):
  expected=F(sum(ns[:3]),3);d=2 if expected.denominator==1 else 3;reason='summa delad med antal'
 elif t.startswith('Lös:'):
  expected=F(ns[1],ns[0]);d=2 if expected.denominator==1 else 3;reason='isolera obekant genom division'
 elif t.startswith('En rektangel'):
  expected=F(ns[0]*ns[1]);reason='area som produkt'
 elif t.startswith('En triangel'):
  expected=F(180-ns[0]-ns[1]);d=3;reason='vinkelsumma och två operationer'
 elif t.startswith('Vilket tal är lika med'):
  expected=F('0.6');reason='samma värde i olika talrepresentationer'
 elif t.startswith('Vilket tal är störst'):
  expected=max(map(num,q['options']));d=1;reason='positionssystem och jämförelse'
 elif t.startswith('Du har'):
  expected=F(ns[0]-ns[1]);reason='subtraktion i vardagssituation'
 elif t.startswith('En jacka'):
  expected=F(ns[0]*ns[1],100);reason='procent av belopp'
 elif t.startswith('En vara'):
  expected=F(ns[0]*(100-ns[1]),100);d=3;reason='beräkna rabatt och nytt pris'
 elif '%' in t:
  expected=F(ns[0]*ns[1],100);d=3 if expected.denominator!=1 else 2;reason='procent av belopp'
 else:raise ValueError(t)
 if 'Avrunda till två decimaler' in t: expected=rounded(expected,2);d=3
 if 'Avrunda till en decimal' in t: expected=rounded(expected,1);d=3
 assert expected==num(q['answer']),(q['id'],expected,q['answer'])
 assert sum(num(o)==expected for o in q['options'])==1,(q['id'],q['options'])
 return d,reason
# Every remaining item was reviewed by prompt; defaults are short recall, explicit overrides require interpretation, application or reasoning.
level2=set('''svenska-1-p7 svenska-3-p3 svenska-4-p3 svenska-5-p4 svenska-5-p5 svenska-5-p6 svenska-8-p1 svenska-8-p5 svenska-8-p7 svenska-8-p8 svenska-11-p2 svenska-12-p1 svenska-12-p7 svenska-15-p1 svenska-15-p2 svenska-16-p1 svenska-16-p6 svenska-16-p7 svenska-16-p9 svenska-20-p2 svenska-20-p4 svenska-20-p5 engelska-3-p4 engelska-3-p5 engelska-10-p1 engelska-10-p2 engelska-10-p3 engelska-10-p9 engelska-10-p10 engelska-11-p2 engelska-11-p3 engelska-11-p4 engelska-15-p1 engelska-15-p2 engelska-16-p1 engelska-16-p5 engelska-16-p6 engelska-16-p8 engelska-16-p9 engelska-16-p10 engelska-20-p1 engelska-23-p2 geografi-5-p1 geografi-7-p2 geografi-7-p3 geografi-8-p4 geografi-8-p5 geografi-13-p5 historia-1-p1 historia-1-p5 historia-6-p7 historia-12-p4 historia-12-p6 historia-18-p1 historia-18-p3 religion-1-p5 religion-1-p6 religion-1-p9 religion-6-p10 religion-7-p1 religion-10-p4 religion-10-p5 religion-10-p9 religion-11-p1 religion-13-p1 fysik-8-p2 fysik-15-p1'''.split())
level3=set('''geografi-16-p1 historia-1-p7 historia-12-p5 historia-18-p4 religion-6-p9'''.split())
rows=[];mathcount=0
for s,v in bank['subjects'].items():
 for b in v['blocks']:
  for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[]):
   if q['id'] not in ids:continue
   if s=='matte': d,reason=math(q);mathcount+=1
   elif q['id'] in level3:d,reason=3,'sammanvägning av samband eller källperspektiv'
   elif q['id'] in level2:d,reason=2,'begreppstolkning, enkel tillämpning eller samband'
   else:d,reason=1,'kort faktakunskap, ordigenkänning eller grundläggande regel'
   rows.append(dict(id=q['id'],grade=b['grade'],subject=s,question=q['question'],answer=q['answer'],difficulty=d,reason=reason))
assert len(rows)==len(ids)==247 and mathcount==122
assert (level2|level3)<={r['id'] for r in rows}
assert {r['question']:r['difficulty'] for r in rows if r['subject']=='matte' and r['grade']==3}=={r['question']:r['difficulty'] for r in rows if r['subject']=='matte' and r['grade']==5}
print(json.dumps({'status':'Provisional review of task demand, not empirical calibration. Historical source IDs unchanged. Arithmetic verification: 122 source records.','rows':rows},ensure_ascii=False,indent=2))
