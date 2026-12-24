"""Independent numerical checks against the generated correct options."""
from pathlib import Path
import math,itertools,json,statistics
from fractions import Fraction as F
root=Path(__file__).resolve().parents[1]
cat=json.loads((root/'millionaire-catalog-v1.json').read_text())
q={a['id'].removeprefix('mil-253-'):a for a in cat['authored'] if a['id'].startswith('mil-253-')}
n=0
def check(id,answer,calc,expected):
 global n
 assert calc==expected,(id,calc,expected)
 assert q[id]['answer']==answer,(id,q[id]['answer'],answer)
 n+=1
check('matte-3-01','96 km/h',F(120)/(F(60,80)+F(60,120)),96)
check('matte-3-02','13,0 %',round(100*(1-100/115),1),13.0)
check('matte-3-03','40',F(96,12)*(7-2),40)
check('matte-3-04','Den första har dubbla volymen',F(2**2,2),2)
check('matte-4-01','2',F(2)+F(3,2),F(7,4)*2)
check('matte-4-02','7/15',F(2*3*7,10*9),F(7,15))
check('matte-4-03','84 cm²',math.isqrt(21*8*7*6),84)
check('matte-4-04','25',10**2//4,25)
check('matte-5-01','60',len(set(itertools.permutations('ANANAS'))),60)
a=2
for i in range(5): a=2*a+1
check('matte-5-02','95',a,95)
check('matte-5-03','24',F(12)/(1-F(1,2)),24)
check('matte-5-04','2',3*2**2-6*2,0)
check('logik-3-01','10',len(list(itertools.combinations(range(5),2))),10)
check('logik-3-04','24',16+14-6,24)
check('logik-4-01','8',sum((a+b)%2==0 for a,b in itertools.permutations(range(1,6),2)),8)
check('logik-4-03','3',sum(p.index('A')<p.index('B')<p.index('D') and p.index('C')<p.index('D') for p in itertools.permutations('ABCD')),3)
check('logik-4-04','6',len(list(itertools.combinations(range(4),2))),6)
check('logik-5-01','2/3',F(2,3),F(1,2)/(F(1,2)+F(1,4)))
check('logik-5-02','45',30*3//2,45)
check('logik-5-03','120',math.factorial(6-1),120)
check('fysik-3-01','12 N',8*F(3,2),12)
check('fysik-3-02','1,5 kWh',F(750,1000)*2,F(3,2))
check('fysik-3-03','Det snabbare har fyra gånger så stor energi',F(8**2,4**2),4)
check('fysik-4-01','0,60',F(60,100),F(3,5))
check('fysik-4-02','20 eV',1*20,20)
check('fysik-4-03','1 J',F(200,2)*F(1,10)**2,1)
check('fysik-4-04','15 cm från linsen',1/(F(1,10)-F(1,30)),15)
check('fysik-5-01','50 %',1-F(300,600),F(1,2))
check('fysik-5-03','2 m/s',F(2*6,2+4),2)
check('kemi-3-01','4 g H₂',max([F(4,2),F(32,32),F(28,28),F(44,44)]),2)
check('kemi-3-02','H₂O',max([F(16,18),F(32,44),F(16,28),F(16,32)]),F(16,18))
check('kemi-4-01','0,125 mol',F(1,2)*F(250,1000),F(1,8))
check('kemi-4-02','10 mL',F(20,1000)*F(1,10)/F(2,10)*1000,10)
check('kemi-4-04','Al₂(SO₄)₃',2*3-3*2,0)
check('kemi-5-03','Det blir 1,5 gånger så stort',F(450,300),F(3,2))
print(n,'numerical/logic checks passed for 2.53')
