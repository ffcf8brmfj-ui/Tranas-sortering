"""Reproducible, separate catalogue. Does not mutate source banks."""
import collections, hashlib, json, pathlib, re, unicodedata
ROOT=pathlib.Path(__file__).resolve().parents[1]
def read(n,sha):
    b=(ROOT/n).read_bytes()
    assert hashlib.sha1(f'blob {len(b)}\0'.encode()+b).hexdigest()==sha,n
    return json.loads(b)
def key(s): return re.sub(r'[^\w]+',' ',unicodedata.normalize('NFKC',s).casefold()).strip()
adult=read('adult-question-bank-v1.json','f9899e603494d5b44de918f9a3b52a161129f235')
child=read('question-bank-teacher-review-v1.json','eeadb85be61fee0f2126a6210594682ae1ae2f1c')
catalog={'revision':'2.52','sourceRevisions':{'adult':'2.51','child':'2.46'},'profiles':{},'authored':[]}
counts=collections.Counter()
def valid(q):
    return (len(q.get('options',[]))==4 and len(set(q['options']))==4
        and q.get('correctIndex') in range(4) and q['options'][q['correctIndex']]==q.get('answer')
        and bool(q.get('explanation')) and isinstance(q.get('question'),str)
        and q.get('languageMode') not in ('listen','listening','listen-to-target','write','writing','order'))
for grade,bank in [(3,child),(5,child),(6,child),(20,adult)]:
    bysubject=catalog['profiles'][str(grade)]={}
    for sid,s in bank['subjects'].items():
        rows=[]; seen=set()
        blocks=[b for b in s['blocks'] if b['grade']==grade]
        for i,b in enumerate(blocks):
            for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[]):
                k=key(q.get('question',''))
                if not valid(q) or k in seen: continue
                seen.add(k)
                # Prefer actual difficulty, use topic order as stable secondary signal.
                difficulty=q.get('difficulty') or 1
                concept=key(re.sub(r'\d+(?:[,.]\d+)?',' TAL ',q['question']))
                # Related variants are a single family; numeric near-clones grouped by stem.
                # Language prompts with different specific words remain distinct.
                group=concept
                rows.append((difficulty,i,q['id'],group,b['title']))
        if not rows: continue
        rows.sort(key=lambda r:(r[0],r[1],r[2]))
        entries=[]
        for i,(d,_,qid,group,topic) in enumerate(rows):
            tier=min(3, max(1,d)) if grade==20 else min(5,1+(i*5)//len(rows))
            entries.append([qid,tier,hashlib.sha256(group.encode()).hexdigest()[:16]])
        bysubject[sid]=entries
for line in (ROOT/'tools/millionaire-hard-252.txt').read_text().splitlines():
    if not line or line.startswith('#'): continue
    sid,tier,prompt,answer,a,b,c,hint,why=line.split('|')
    tier=int(tier); counts[sid,tier]+=1
    qid=f'mil-252-{sid}-{tier}-{counts[sid,tier]:02}'
    assert len(set([answer,a,b,c]))==4 and hint and why and tier in (4,5)
    q={'id':qid,'subject':sid,'tier':tier,'question':prompt,'options':[answer,a,b,c],'answer':answer,'explanation':why,'hint':hint,'group':key(prompt),'source':'new-authored-2.52'}
    catalog['authored'].append(q)
    catalog['profiles']['20'][sid].append([qid,tier,hashlib.sha256(q['group'].encode()).hexdigest()[:16]])
# Freeze the exact 2.52 catalog before adding a new layer. Old snapshots and
# server tier assignments must remain valid.
old=json.dumps(catalog,ensure_ascii=False,separators=(',',':'))+'\n'
raw=old.encode()
assert hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()=='995f8d012696eebf2984221928c76610f3abf39f'
catalog['revision']='2.53'
counts=collections.Counter()
seen={key(q['question']) for s in adult['subjects'].values() for b in s['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
seen.update(key(q['question']) for q in catalog['authored'])
for line in (ROOT/'tools/millionaire-hard-253.txt').read_text().splitlines():
    if not line or line.startswith('#'): continue
    sid,tier,prompt,answer,a,b,c,hint,why=line.split('|')
    tier=int(tier); counts[sid,tier]+=1
    qid=f'mil-253-{sid}-{tier}-{counts[sid,tier]:02}'
    assert len(set([answer,a,b,c]))==4 and hint and why and tier in (3,4,5)
    assert key(prompt) not in seen,prompt
    seen.add(key(prompt))
    q={'id':qid,'subject':sid,'tier':tier,'question':prompt,'options':[answer,a,b,c],'answer':answer,'explanation':why,'hint':hint,'group':key(prompt),'source':'new-authored-2.53'}
    catalog['authored'].append(q)
    catalog['profiles']['20'][sid].append([qid,tier,hashlib.sha256(q['group'].encode()).hexdigest()[:16]])
assert len(counts)==30 and set(counts.values())=={4}
# Verify the exact published 2.53 catalogue before appending 2.55.
raw=(json.dumps(catalog,ensure_ascii=False,separators=(',',':'))+'\n').encode()
assert hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()=='8f49c88503aa7f30efbf40e8b08613c816b83ba3'
catalog['revision']='2.55'
added=collections.Counter()
# Each authored child question belongs to its own profile, never to the source learning bank.
for grade in (3,5,6):
    seen_by_grade={key(q['question']) for s in child['subjects'].values() for b in s['blocks'] if b['grade']==grade for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
    for line in (ROOT/'tools/millionaire-child-255.txt').read_text().splitlines():
        if not line or line.startswith('#'): continue
        g,sid,tier,prompt,answer,a,b,c,hint,why=line.split('|')
        if int(g)!=grade: continue
        tier=int(tier)
        assert tier in (4,5) and sid in catalog['profiles'][str(grade)]
        assert key(prompt) not in seen_by_grade and len(set([answer,a,b,c]))==4 and hint and why,prompt
        seen_by_grade.add(key(prompt))
        added[g,sid,tier]+=1
        qid=f'mil-255-g{g}-{sid}-{tier}-{added[g,sid,tier]:02}'
        q={'id':qid,'subject':sid,'tier':tier,'grade':grade,'question':prompt,'options':[answer,a,b,c],'answer':answer,'explanation':why,'hint':hint,'group':key(prompt),'source':'new-authored-2.55'}
        catalog['authored'].append(q)
        catalog['profiles'][g][sid].append([qid,tier,hashlib.sha256(q['group'].encode()).hexdigest()[:16]])
for line in (ROOT/'tools/millionaire-hard-255.txt').read_text().splitlines():
    if not line or line.startswith('#'): continue
    sid,tier,prompt,answer,a,b,c,hint,why=line.split('|')
    tier=int(tier)
    assert tier in (4,5) and sid in catalog['profiles']['20']
    assert key(prompt) not in seen and len(set([answer,a,b,c]))==4 and hint and why,prompt
    seen.add(key(prompt))
    added['20',sid,tier]+=1
    qid=f"mil-255-{sid}-{tier}-{added['20',sid,tier]:02}"
    q={'id':qid,'subject':sid,'tier':tier,'grade':20,'question':prompt,'options':[answer,a,b,c],'answer':answer,'explanation':why,'hint':hint,'group':key(prompt),'source':'new-authored-2.55'}
    catalog['authored'].append(q)
    catalog['profiles']['20'][sid].append([qid,tier,hashlib.sha256(q['group'].encode()).hexdigest()[:16]])
assert all(sum(n for (g,s,t),n in added.items() if g==str(grade))==count for grade,count in [(3,10),(5,10),(6,10),(20,40)])
assert all(added['20',sid,tier]==2 for sid in catalog['profiles']['20'] for tier in (4,5))
for g,ss in catalog['profiles'].items():
    for s,qs in ss.items():
        cnt=collections.Counter(q[1] for q in qs)
        assert all(cnt[t]>=n for t,n in enumerate([4,3,5,4,4],1)),(g,s,cnt)
        assert len({q[0] for q in qs})==len(qs)
        assert all(q[2] for q in qs)
        print(g,s,dict(sorted(cnt.items())))
(ROOT/'millionaire-catalog-v1.json').write_text(json.dumps(catalog,ensure_ascii=False,separators=(',',':'))+'\n')
