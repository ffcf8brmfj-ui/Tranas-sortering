"""Independently verify the numerical exercises added in revision 2.50."""
from fractions import Fraction as F
from statistics import median
from pathlib import Path
import json,re
bank=json.loads((Path(__file__).parent.parent/'adult-question-bank-v1.json').read_text())
new={q['id'][6:-4]:q for s in bank['subjects'].values() for b in s['blocks'] for q in b.get('practiceAlternatives',[]) if q.get('bankRevision')=='2.50'}
assert len(new)==192
# For each quantitative prompt, solve using the numbers stated in the question.
# Use Fraction for exact values; signed responses use Swedish words for the sign.
def nums(q):
    text=q.replace('m²','m').replace('m³','m').replace('s²','s').replace('km²','km')
    return [F(x.replace(' ','').replace(',','.')) for x in re.findall(r'\d+(?: \d{3})*(?:,\d+)?',text)]
def numeric(s):
    s=s.lower().replace('minus ','-').replace('plus ','+')
    m=re.search(r'[+-]?\d+(?: \d{3})*(?:,\d+)?',s)
    return F(m[0].replace(' ','').replace(',','.'))
formulas={
'geografi-06-q02':lambda n:n[1]*100000/n[0],
'geografi-06-q03':lambda n:n[1]-n[0],
'geografi-08-q02':lambda n:n[0]/n[1],
'geografi-08-q06':lambda n:n[0]-n[1],
'fysik-01-q02':lambda n:(n[1]-n[0])/n[2],
'fysik-01-q06':lambda n:n[0]*n[1],
'fysik-02-q02':lambda n:n[0]*n[1]*n[2],
'fysik-02-q05':lambda n:100*n[1]/n[0],
'fysik-03-q02':lambda n:1/(1/n[0]+1/n[1]),
'fysik-03-q03':lambda n:n[0]/n[1],
'fysik-04-q02':lambda n:n[1]/n[0],
'fysik-05-q03':lambda n:n[0]*n[1]*n[2],
'fysik-05-q05':lambda n:n[2]*n[1]/n[0],
'fysik-06-q03':lambda n:n[0]+n[1],
'fysik-07-q03':lambda n:n[0],
'fysik-08-q02':lambda n:sum(n)/len(n),
'kemi-03-q02':lambda n:n[0]/n[1],
'kemi-03-q03':lambda n:n[0]/n[1],
'kemi-03-q05':lambda n:100*n[1]/n[0],
'kemi-07-q05':lambda n:n[0]*n[1]/n[2],
'kemi-08-q02':lambda n:n[0],
'samhallskunskap-03-q02':lambda n:100*(n[-1]-n[-2])/n[-2],
'samhallskunskap-06-q02':lambda n:n[1]+n[2],
'samhallskunskap-07-q05':lambda n:n[1]/n[0],
'samhallskunskap-08-q02':lambda n:median(n),
}
for k,formula in formulas.items():
    q=new[k]; expected=formula(nums(q['question']))
    def val(option):
        if k=='fysik-07-q03' and 'dagar' in option:return numeric(option)/365
        return numeric(option.split(':',1)[1] if k=='geografi-06-q02' else option)
    assert val(q['answer'])==expected,(k,expected,q['answer'])
    assert len({val(x) for x in q['options']})==4,k
# Quantity relationships expressed in words or requiring chemistry notation.
extra={
'fysik-01-q03':'Den tyngre har dubbelt så stor rörelsemängd',
'fysik-01-q05':'Den fyrdubblas',
'fysik-03-q05':'Den fördubblas',
'fysik-08-q03':'Genom att dra bort 0,20 kg så att resultatet blir 3,30 kg',
'kemi-01-q02':'Två positiva elementarladdningar',
'kemi-03-q06':'3 mol',
'kemi-05-q03':'Minus 2',
'kemi-05-q06':'Plus 6',
'biologi-02-q02':'50 %',
'samhallskunskap-03-q05':'Det minskar med 500 kronor',
}
# The manual computations underlying these assertions are 4/2, 2², 2*Q,
# 3.50-0.20, 12-10, 3*(2/2), -2*1, -2-4*(-2), 1/2, and 2000-2500.
for k,expected in extra.items():assert new[k]['answer']==expected,(k,expected)
print(f'{len(formulas)+len(extra)} nya räkne- och storleksfacit kontrollerade')
