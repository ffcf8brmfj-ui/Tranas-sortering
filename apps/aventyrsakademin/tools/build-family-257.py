"""Generate deterministic, age-specific family mission catalog from pinned banks.
No question is created or modified; max 12 distinct groups per tier and subject."""
import hashlib,json,pathlib,collections
ROOT=pathlib.Path(__file__).resolve().parents[1]
def read(name,sha):
    raw=(ROOT/name).read_bytes()
    assert hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()==sha,name
    return json.loads(raw)
child=read('question-bank-teacher-review-v1.json','eeadb85be61fee0f2126a6210594682ae1ae2f1c')
catalog=read('millionaire-catalog-v1.json','576176bd4cf81b579ca0fe967464ed7535ab3134')
adult=read('adult-question-bank-v1.json','f9899e603494d5b44de918f9a3b52a161129f235')
src={q['id']:(s,b['grade'],q) for s,v in child['subjects'].items() for b in v['blocks'] for q in b['practiceQuestions']+b.get('diagnostic',{}).get('questions',[])+b.get('practiceAlternatives',[])}
asrc={q['id']:q for v in adult['subjects'].values() for b in v['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
for q in catalog['authored']:
    if q.get('grade') in (3,5,6):src[q['id']]=(q['subject'],q['grade'],q)
    else:asrc[q['id']]=q
rows=[];counts=collections.Counter();tiercounts=collections.Counter()
def quote(s):return "'"+s.replace("'","''")+"'"
def arr(xs):return 'array['+','.join(map(quote,xs))+']'
def row(grade,i,s,t,g,q):
    assert isinstance(g,str) and g and t in range(1,6)
    assert len(set(q['options']))==len(q['options'])==4 and q['answer'] in q['options']
    assert q['question'] and q['explanation']
    return '('+','.join([str(grade),quote('fm-'+i),quote(s),str(t),quote(g),quote(q['question']),arr(q['options']),quote(q['answer']),quote(q['explanation'])])+')'
for grade in (3,5,6):
    for subject,items in catalog['profiles'][str(grade)].items():
        seen=set()
        for tier in range(1,6):
            # Deterministic hash order avoids always selecting the first authored levels.
            candidates=sorted((x for x in items if x[1]==tier),key=lambda x:hashlib.sha256(('fm257'+str(grade)+x[0]).encode()).hexdigest())
            for i,t,g in candidates:
                if g in seen:continue
                sid,original_grade,q=src[i]
                assert sid==subject and (grade==original_grade or (subject=='matte' and {grade,original_grade}<={3,5}))
                rows.append(row(grade,i,subject,t,g,q));seen.add(g)
                counts[grade]+=1;tiercounts[grade,subject,tier]+=1
                if tiercounts[grade,subject,tier]>=12:break
        assert len(seen)>=30,(grade,subject,len(seen))
# Production adult rows copied from trusted existing 2.56 catalog; validate exact snapshot in CI fixture.
adult_rows=[]
for s,items in catalog['profiles']['20'].items():
    for i,t,g in items:adult_rows.append(row(20,i,s,t,g,asrc[i]))
assert len(adult_rows)==1628
header='insert into aa_private.fm_catalog(grade,id,subject,tier,family_key,prompt,options,answer,explanation) values\n'
seed=header+',\n'.join(rows)+';\n'
copy="""insert into aa_private.fm_catalog(grade,id,subject,tier,family_key,prompt,options,answer,explanation)
select 20,'fm-'||source_id,subject,tier,family_key,prompt,options,answer,explanation from aa_league.duel_catalog;
do $$begin
 if (select count(*) from aa_private.fm_catalog where grade=20)<>1628 then raise exception 'Invalid adult pool';end if;
end $$;
"""
migration=(ROOT/'tools/family-schema-257.sql').read_text()+seed+copy
assert len(migration.encode())<900000,len(migration.encode())
(ROOT/'tools/family-257-migration-preview.sql').write_text(migration)
# Exact expected rows for CI validation of copied adult source.
(ROOT/'tools/family-257-adult-fixture.sql').write_text('create temporary table fm_adult_expected (like aa_private.fm_catalog including all);\n'+header.replace('aa_private.fm_catalog','fm_adult_expected')+',\n'.join(adult_rows)+';\ndo $$begin if exists((select * from fm_adult_expected except select * from aa_private.fm_catalog where grade=20) union all (select * from aa_private.fm_catalog where grade=20 except select * from fm_adult_expected)) then raise exception \'Adult pool mismatch\';end if;end $$;\n')
print('Family 2.57 child pools',dict(counts),'adult',len(adult_rows),'migration bytes',len(migration.encode()))
