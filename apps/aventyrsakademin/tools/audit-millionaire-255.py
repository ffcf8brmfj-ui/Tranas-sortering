"""Independent arithmetic, logic and profile isolation checks for 2.55."""
import json,itertools,math
from pathlib import Path
from fractions import Fraction as F
root=Path(__file__).resolve().parents[1]
cat=json.loads((root/'millionaire-catalog-v1.json').read_text())
new={q['id'].removeprefix('mil-255-'):q for q in cat['authored'] if q['source']=='new-authored-2.55'}
def check(id,answer,calc,expected):
    assert calc==expected,(id,calc,expected)
    assert new[id]['answer']==answer,(id,new[id]['answer'])
check('matte-4-01','12 cm',max(x for x in range(1,17) if x*(17-x)==60),12)
check('matte-4-02','2 timmar',1/(F(1,6)+F(1,3)),2)
check('matte-5-01','17',next(x for x in range(1,100) if x%5==2 and x%7==3),17)
check('matte-5-02','12π cm²',6*4/2,12)
check('logik-4-01','Pennan',next(p[0] for p in itertools.permutations(('Pennan','Boken','Nyckeln')) if p[0]!='Nyckeln' and p[1]!='Pennan' and p[2]=='Boken'),'Pennan')
check('logik-5-01','12',sum(abs(p.index(0)-p.index(1))!=1 for p in itertools.permutations(range(4))),12)
check('logik-5-02','72',sum(a in (1,2) and c%2==0 for a,b,c in itertools.permutations(range(10),3)),72)
check('fysik-4-01','2 Ω',1/(F(1,6)+F(1,3)),2)
check('fysik-4-02','2 m/s',F(8,10)/F(4,10),2)
check('fysik-5-01','60 V',240*F(150,600),60)
check('fysik-5-02','120 kPa',200*F(3,5),120)
check('kemi-4-01','+1',3-2,1)
check('biologi-5-01','50 %',sum(a!=b for a,b in itertools.product('Aa',repeat=2)),2)
check('samhallskunskap-4-01','Relativ majoritet men inte absolut majoritet',max([48,30,25,17])==48<60,True)
check('samhallskunskap-4-02','Det minskar',F(110,120)<1,True)
check('g3-matte-5-01','20',28-2*4,20)
check('g3-matte-4-01','11.20',10*60+35+45,11*60+20)
check('g3-samhallskunskap-5-01','Kull',max([2,1,1]),2)
check('g5-matte-5-01','4,55 km',F(275,100)+F(1800,1000),F(455,100))
check('g5-matte-4-01','9',36//4,9)
check('g6-matte-5-01','300 kr',240/F(8,10),300)
check('g6-matte-4-01','42 cm²',12*7//2,42)
assert len(new)==70
for q in new.values():
    assert q['answer'] in q['options'] and len(set(q['options']))==4
    profiles=[int(g) for g,ss in cat['profiles'].items() if any(q['id']==x[0] for entries in ss.values() for x in entries)]
    assert profiles==[q['grade']],q['id']
print('22 numerical/logic checks, 70 option and profile isolation checks passed.')
