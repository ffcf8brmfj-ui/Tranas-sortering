"""Read-only inventory of published question sources; flags are review leads, not verdicts."""
import collections as C
import hashlib, json, pathlib, re, unicodedata
ROOT=pathlib.Path(__file__).resolve().parents[1]
def load(name, sha):
    raw=(ROOT/name).read_bytes()
    assert hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()==sha, name
    return json.loads(raw)
def exact(s):
    return ' '.join(unicodedata.normalize('NFC', s).split())
def norm(s):
    return exact(s).casefold()
def concept(s):
    s=norm(s)
    s=re.sub(r'^(du ska förklara detta för en klasskamrat:|vilket begrepp passar beskrivningen:|vilket ämnesord beskriver följande\?|välj rätt begrepp[.:]?|vilket ord hör ihop med beskrivningen\?|vilket begrepp beskrivs\?)\s*','',s)
    return re.sub(r'\s+vilket begrepp menas\??$','',s).rstrip(' .?')
def inspect(rows):
    exacts=C.defaultdict(list); concepts=C.defaultdict(list); answers=C.defaultdict(list); flags=C.Counter(); examples=C.defaultdict(list)
    for q in rows:
        opts=q['options']; a=q['answer']; p=q['question']; why=q['explanation']; ident=q['id']
        assert isinstance(p,str) and p.strip() and isinstance(why,str) and why.strip(),ident
        assert len(opts)==4 and all(isinstance(o,str) and o.strip() for o in opts),ident
        assert len(set(map(exact,opts)))==4 and a in opts,ident
        if 'correctIndex' in q: assert type(q['correctIndex'])==int and 0<=q['correctIndex']<4 and opts[q['correctIndex']]==a,ident
        exacts[norm(p)].append(q); concepts[(concept(p),norm(a))].append(q); answers[norm(a)].append(q)
        checks={'short_explanation':len(why.split())<=3,'long_answer_cue': len(a)>=35 and len(a)>2.2*max(len(o) for o in opts if o!=a),'case_sensitive_options':len(set(map(norm,opts)))<4,'unknown_difficulty':q.get('difficulty',q.get('tier')) is None,'outside_runtime_difficulty':type(q.get('difficulty')) is int and q['difficulty']>4}
        for k,yes in checks.items():
            if yes: flags[k]+=1; examples[k].append(ident)
    near=[]
    for items in answers.values():
        for i,q in enumerate(items):
            for other in items[i+1:]:
                first,second=concept(q['question']),concept(other['question'])
                if first==second: continue
                a,b=set(re.findall(r'\w+',first)),set(re.findall(r'\w+',second))
                if min(len(a),len(b))>=5 and len(a&b)/len(a|b)>=.8: near.append([q['id'],other['id']])
    return {'near_text_candidate_pairs':near,'records':len(rows),'exact_duplicate_groups':sum(len(v)>1 for v in exacts.values()),'conflicting_answer_groups':sum(len({q['answer'] for q in v})>1 for v in exacts.values()),'concept_candidate_groups':sum(len(v)>1 for v in concepts.values()),'flags':dict(flags),'flag_ids':dict(examples),'concept_candidate_ids':[[q['id'] for q in v] for v in concepts.values() if len(v)>1]}
def main():
    child=load('question-bank-teacher-review-v1.json','eeadb85be61fee0f2126a6210594682ae1ae2f1c')
    adult=load('adult-question-bank-v1.json','f9899e603494d5b44de918f9a3b52a161129f235')
    cat=load('millionaire-catalog-v1.json','576176bd4cf81b579ca0fe967464ed7535ab3134')
    report={'source_groups':{},'catalog_profiles':{},'notes':['Case-sensitive answers may be intentional; length and similarity flags require human review.','Exact groups scoped to subject and grade; mirrored 3/5 math intentionally preserved.','No factual or curriculum certification is implied.']}
    sources={}; blocks=C.Counter()
    for bank in (child,adult):
        for sid,subject in bank['subjects'].items():
            rows=C.defaultdict(list)
            for block in subject['blocks']:
                g=block['grade']; blocks[g]+=1
                for q in block['practiceQuestions']+block['diagnostic']['questions']+block.get('practiceAlternatives',[]):
                    assert q['id'] not in sources,q['id']
                    assert q['grade']==g,q['id']
                    sources[q['id']]=(sid,g,q);rows[g].append(q)
            for g,items in rows.items(): report['source_groups'][f'{g}:{sid}']=inspect(items)
    for q in cat['authored']:
        assert q['id'] not in sources,q['id'];sources[q['id']]=(q['subject'],q.get('grade',20),q)
    authored=C.defaultdict(list)
    for q in cat['authored']: authored[q.get('grade',20),q['subject']].append(q)
    report['authored_groups']={f'{g}:{s}':inspect(qs) for (g,s),qs in authored.items()}
    for grade,subjects in cat['profiles'].items():
        result={}
        for sid,items in subjects.items():
            tiers=C.defaultdict(list);ids=set()
            for ident,tier,group in items:
                source,g,q=sources[ident]
                assert source==sid and (g==int(grade) or sid=='matte' and {g,int(grade)}<={3,5}),ident
                assert ident not in ids and tier in range(1,6) and group,ident
                ids.add(ident);tiers[tier].append(group)
            assert set(tiers)==set(range(1,6)),(grade,sid)
            result[sid]={'records':len(items),'groups':len({g for groups in tiers.values() for g in groups}),'tier_counts':{t:len(gs) for t,gs in sorted(tiers.items())},'tier_groups':{t:len(set(gs)) for t,gs in sorted(tiers.items())}}
        report['catalog_profiles'][grade]=result
    report['blocks']=dict(blocks)
    print(json.dumps(report,ensure_ascii=False,indent=2))
if __name__=='__main__':main()
