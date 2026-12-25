"""Generate additive game supplement and server seed; never alter historical source files."""
import json, pathlib, re
root=pathlib.Path(__file__).resolve().parents[1]
cat=json.loads((root/'millionaire-catalog-v1.json').read_text())
raw=[q for name in ('question-bank-teacher-review-v1.json','adult-question-bank-v1.json') for s in json.loads((root/name).read_text())['subjects'].values() for b in s['blocks'] for q in b['practiceQuestions']+b['diagnostic']['questions']+b.get('practiceAlternatives',[])] + cat['authored']
known={re.sub(r'\W+',' ',q['question'].casefold()).strip() for q in raw}
rows=[]
for line in (root/'tools/closing-questions-260.tsv').read_text().splitlines():
 g,s,t,p,a,b,c,d,why,hint=line.split('|');g=int(g);t=int(t)
 assert s in cat['profiles'][str(g)] and 1<=t<=5
 assert len({a,b,c,d})==4 and all(x.strip() for x in (p,a,b,c,d,why,hint))
 norm=re.sub(r'\W+',' ',p.casefold()).strip()
 assert norm not in known,(g,s,p)
 assert not any(q['grade']==g and q['subject']==s for q in rows)
 ident=f'mil-260-{g}-{s}-01'
 group=ident
 previous=None
 if (g,s)==(3,'biologi'):
  previous='biologi-26-p2-r34';group=next(x[2] for x in cat['profiles']['3']['biologi'] if x[0]==previous)
 row=dict(id=ident,grade=g,subject=s,tier=t,question=p,options=[a,b,c,d],answer=a,explanation=why,hint=hint,group=group,source='new-authored-2.60')
 if previous:row['replacesGameId']=previous
 rows.append(row)
assert len(rows)==42
assert sum(q['grade']==20 for q in rows)==10
assert len({q['question'] for q in rows})==41
js="""/* Generated additive 2.60 game catalog; original banks and saved snapshots stay intact. */
(function(root){'use strict';
const rows=PAYLOAD;
function apply(cat){
 if(cat.__closing260)return cat;
 const ids=new Set(cat.authored.map(q=>q.id));
 for(const subjects of Object.values(cat.profiles))for(const entries of Object.values(subjects))for(const [id] of entries)ids.add(id);
 for(const q of rows){const items=cat.profiles[String(q.grade)]?.[q.subject];if(!items||ids.has(q.id)||q.replacesGameId&&!items.some(r=>r[0]===q.replacesGameId&&r[2]===q.group))throw Error('Fel i tilläggskatalog: '+q.id)}
 for(const q of rows){const items=cat.profiles[String(q.grade)][q.subject];if(q.replacesGameId)items.splice(items.findIndex(r=>r[0]===q.replacesGameId),1);items.push([q.id,q.tier,q.group]);cat.authored.push({...q})}
 cat.__closing260=true;return cat;
}
const api={apply,rows};
if(typeof module==='object'&&module.exports)module.exports=api;else root.AAClosing260=api;
})(typeof globalThis==='object'?globalThis:this);
""".replace('PAYLOAD',json.dumps(rows,ensure_ascii=False,separators=(',',':')))
def lit(s):return "'"+s.replace("'","''")+"'"
def arr(xs):return 'array['+','.join(map(lit,xs))+']'
adults=[q for q in rows if q['grade']==20]
def ins(table,cols,rs):
 return 'insert into '+table+'('+cols+') values\n'+',\n'.join('('+','.join(v)+')' for v in rs)+';\n'
sql='''-- 2.60 additive game question seed, atomic. No existing records modified.
do $$begin
 if (select count(*) from aa_league.millionaire_catalog)<>1636 or (select count(*) from aa_league.duel_catalog where active)<>1628 or (select count(*) from aa_private.fm_catalog where active)<>3530 then raise exception 'Unexpected 2.59 starting catalog';end if;
end$$;
'''
sql+=ins('aa_league.millionaire_catalog','id,subject,tier,answer,options',[(lit(q['id']),lit(q['subject']),str(q['tier']),lit(q['answer']),arr(q['options'])) for q in adults])
sql+=ins('aa_league.duel_catalog','id,source_id,subject,tier,family_key,prompt,options,answer,explanation',[(lit('duel-'+q['id']),lit(q['id']),lit(q['subject']),str(q['tier']),lit(q['group']),lit(q['question']),arr(q['options']),lit(q['answer']),lit(q['explanation'])) for q in adults])
sql+=ins('aa_private.fm_catalog','grade,id,subject,tier,family_key,prompt,options,answer,explanation',[(str(q['grade']),lit('fm-'+q['id']),lit(q['subject']),str(q['tier']),lit(q['group']),lit(q['question']),arr(q['options']),lit(q['answer']),lit(q['explanation'])) for q in rows])
sql+='''do $$begin
 if (select count(*) from aa_league.millionaire_catalog)<>1646 or (select count(*) from aa_league.duel_catalog where active)<>1638 or (select count(*) from aa_private.fm_catalog where active)<>3572 then raise exception 'Incorrect 2.60 final catalog';end if;
end$$;
'''
for name,content in [('closing-260.js',js),('tools/closing-260.sql',sql)]:
 p=root/name
 if '--check' in __import__('sys').argv:assert p.read_text()==content,name
 else:p.write_text(content)
