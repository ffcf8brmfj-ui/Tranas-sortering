"""Generate the private 2.56 duellcatalog and SQL from pinned, reviewed source versions.
No source bank is modified. Output is deterministic, and the same SQL is used in CI and production."""
import hashlib, json, pathlib, collections
ROOT=pathlib.Path(__file__).resolve().parents[1]
def read(name,sha):
    raw=(ROOT/name).read_bytes()
    assert hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()==sha,name
    return json.loads(raw)
bank=read('adult-question-bank-v1.json','f9899e603494d5b44de918f9a3b52a161129f235')
cat=read('millionaire-catalog-v1.json','576176bd4cf81b579ca0fe967464ed7535ab3134')
sources={q['id']:q for s in bank['subjects'].values() for b in s['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])}
sources.update({q['id']:q for q in cat['authored']})
rows=[]; groups=collections.defaultdict(set); by_tier=collections.defaultdict(set)
for sid,items in cat['profiles']['20'].items():
    for source,tier,group in items:
        q=sources[source]
        assert q.get('grade',20)==20 and q.get('subject',sid)==sid
        assert len(q['options'])==len(set(q['options']))==4 and q['answer'] in q['options']
        assert q['question'] and q['explanation'] and tier in range(1,6) and group
        groups[group].add(sid);by_tier[sid,tier].add(group)
        rows.append(('duel-'+source,source,sid,tier,group,q['question'],q['options'],q['answer'],q['explanation']))
assert len(rows)==len({r[0] for r in rows})==1628
assert len(by_tier)==50 and min(map(len,by_tier.values()))>=4
assert all(len(sids)==1 for sids in groups.values()),'cross-subject repeated group'
assert len({r[4] for r in rows if r[3]==5})==100
def quote(s): return "'"+s.replace("'","''")+"'"
def arr(xs): return 'array['+','.join(map(quote,xs))+']'
seed="-- Generated from the pinned 2.55 adult millionaire catalog and 2.51 adult bank.\ninsert into aa_league.duel_catalog(id,source_id,subject,tier,family_key,prompt,options,answer,explanation) values\n"
seed+=',\n'.join('('+','.join([quote(i),quote(source),quote(sid),str(t),quote(g),quote(p),arr(opts),quote(a),quote(why)])+')' for i,source,sid,t,g,p,opts,a,why in rows)+';\n'
schema=(ROOT/'tools/duel-schema-256.sql').read_text()
integrity=(ROOT/'tools/duel-integrity-256.sql').read_text()
(ROOT/'tools/duel-256-migration-preview.sql').write_text(schema+seed+integrity)
# CI reconstructs the existing reviewed source catalog in an isolated database.
fixture='insert into aa_league.millionaire_catalog(id,subject,tier,answer,options) values\n'+',\n'.join('('+','.join([quote(source),quote(sid),str(t),quote(a),arr(opts)])+')' for _,source,sid,t,_,_,opts,a,_ in rows)+';\n'
(ROOT/'tools/duel-256-fixtures.sql').write_text(fixture)
print('PASS 1,628 source questions, 50 subject/tier pools, 100 unique highest-tier groups, no cross-subject duplicate group')
