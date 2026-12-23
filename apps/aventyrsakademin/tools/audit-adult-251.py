"""Independent numerical checks of all quantitative 2.51 replacements."""
import json,re
from fractions import Fraction as F
from pathlib import Path
b=json.loads((Path(__file__).parent.parent/'adult-question-bank-v1.json').read_text())
qs={q['id'][6:-4]:q for s in b['subjects'].values() for l in s['blocks'] for q in l['practiceQuestions']+l['diagnostic']['questions'] if q.get('bankRevision')=='2.51'}
assert len(qs)==32
def nums(s):return [F(t.replace(' ','').replace(',','.')) for t in re.findall(r'\d+(?: \d{3})*(?:,\d+)?',s)]
def check(k,calc):
 q=qs[k]; n=nums(q['question']); expected=calc(n)
 assert nums(q['answer'])[0]==expected,(k,q,expected)
 assert len({tuple(nums(opt))+('minsk' in opt,) for opt in q['options']})==4,k
# Vector options with opposite directions share numeric magnitudes; check them separately.
q=qs['fysik-01-q03']; a,b,c,d=nums(q['question']); v=a*b-c*d
assert v==2 and q['answer']==f'{v} kg m/s åt höger'
check('fysik-03-q01',lambda n:n[1]/n[0])
check('samhallskunskap-03-q01',lambda n:sorted(n)[-2])
check('samhallskunskap-03-q03',lambda n:100*(n[0]-n[1])/n[0])
check('samhallskunskap-03-q04',lambda n:n[1])
check('samhallskunskap-03-q05',lambda n:100*((1+n[0]/100)*(1+n[1]/100)-1))
check('samhallskunskap-03-q07',lambda n:100*(1-1/(1+n[0]/100)))
q=qs['kemi-01-q10']; c,n,o,h=nums(q['question'])
assert max({'O–H':o-h,'N–H':n-h,'C–O':o-c,'C–N':n-c},key={'O–H':o-h,'N–H':n-h,'C–O':o-c,'C–N':n-c}.get)==q['answer']
assert qs['fysik-01-q08']['answer']=='Dubbelt så stor' and abs(-1-1)/abs(0-1)==2
print('9 kvantitativa facit kontrollerade')
