"""Recalculate answers from the published question text, not generator variables."""
from pathlib import Path
from fractions import Fraction
from statistics import median
from math import isqrt, comb, ceil, prod
import json,re
bank=json.loads((Path(__file__).parent.parent/'adult-question-bank-v1.json').read_text())
def number(s):return Fraction(str(s).replace(',','.'))
def questions(sid):
    for k,b in enumerate(bank['subjects'][sid]['blocks'],1):
        for q in b['practiceQuestions']+b['diagnostic']['questions']:yield k,q
def check(q,answer,probability=False):
    vals=list(map(number,q['options']))
    assert number(q['answer'])==answer,(q['id'],q['answer'],answer)
    assert len(set(vals))==4,q['id']
    if probability:assert all(0<=v<=1 for v in vals),q['id']
math_count=logic_count=0
for k,q in questions('matte'):
    n=list(map(int,re.findall(r'\d+',q['question'])))
    if k==1:a,b,c=n; y=a+b*c
    elif k==2:a,b=n;y=Fraction(a*b,100)
    elif k==3:a,b,c,d=n;y=Fraction(a,b)+Fraction(c,d)
    elif k==4:a,b,c=n;y=Fraction(c-b,a)
    elif k==5:a,b=n;y=a*b
    elif k==6:a,b=n;y=a*b
    elif k==7:a,b=n;y=a*(1+Fraction(b,100))**2
    elif k==8:a,b,c=n;y=Fraction(a,a+b+c)
    elif k==9:y=median(n)
    elif k==10:a,b=n;y=isqrt(a*a+b*b);assert y*y==a*a+b*b
    elif k==11:a,b,c=n;y=a*c+b
    elif k==12:a,b,_=n;d=isqrt(a*a-4*b);assert d*d==a*a-4*b;y=Fraction(a+d,2)
    elif k==13:a,b,c=n;y=a*b*(b-1)*c**(b-2)
    elif k==14:a=n[0];y=comb(a,2)
    check(q,y,k==8);math_count+=1
for k,q in questions('logik'):
    n=list(map(int,re.findall(r'\d+',q['question'])))
    if k==1:y=n[-1]+n[1]-n[0]
    elif k==2:y=n[-1]+n[1]-n[0]
    elif k==3:y=n[-1]*Fraction(n[1],n[0])
    elif k==4:
        a,b=n;y=a%b
        assert all(0<=number(v)<b for v in q['options']),q['id']
    elif k==5:a,b=n;y=3*a+2*b
    elif k==7:a,b,c=n;y=a+b-c
    elif k==8:a,b=n;y=b-a+1
    elif k==9:
        h,m,t=n;v=h*60+m+t;y=f'{v//60:02}:{v%60:02}'
        assert q['answer']==y and len(set(q['options']))==4,q['id']
        assert all(re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d',v) for v in q['options']),q['id']
        logic_count+=1;continue
    elif k==10:
        # A small grammar evaluator using explicit truth functions.
        given,expr=q['question'].split('. Vilka sanningsvärden har ',1)
        env={v:value=='sant' for v,value in re.findall(r'([ABC]) är (sant|falskt)',given)}
        left,right=expr.removesuffix(', i den ordningen?').split(' respektive ')
        def run(e):
            tokens=iter(re.findall(r'\(|\)|inte|och|eller|[ABC]',e))
            def atom(tok):
                if tok in env:return env[tok]
                if tok=='inte':return not atom(next(tokens))
                assert tok=='(',tok
                v=atom(next(tokens));op=next(tokens)
                if op==')':return v
                other=atom(next(tokens));assert next(tokens)==')'
                return v and other if op=='och' else v or other
            result=atom(next(tokens));assert next(tokens,None) is None
            return result
        # The outer parentheses around both expressions ensure their scope.
        a,b=run(left),run(right)
        answer=f'{"Sant" if a else "Falskt"}, {"sant" if b else "falskt"}'
        assert q['answer']==answer,q['id']
        assert set(q['options'])=={'Sant, sant','Sant, falskt','Falskt, sant','Falskt, falskt'},q['id']
        logic_count+=1;continue
    elif k in (6,11):continue # verbal reasoning separately reviewed
    elif k==12:y=prod(n)
    elif k==13:a,b=n;y=ceil(Fraction(a,b))
    elif k==14:a,b=n;y=Fraction(comb(a,2),comb(a+b,2))
    check(q,y,k==14);logic_count+=1
assert (math_count,logic_count)==(154,132)
print(f'{math_count} matematikfacit och {logic_count} beräknings-/sanningslogikfacit verifierade från frågetext')
