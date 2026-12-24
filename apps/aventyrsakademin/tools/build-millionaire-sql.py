import json,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
cat=json.loads((root/'millionaire-catalog-v1.json').read_text())
def lit(s):return "'"+s.replace("'","''")+"'"
auth={q['id']:q for q in cat['authored']}
rows=[]
for sid,entries in cat['profiles']['20'].items():
 for qid,tier,_ in entries:
  if qid not in auth:rows.append('('+','.join([lit(qid),lit(sid),str(tier)])+')')
seed="""insert into aa_league.millionaire_catalog(id,subject,tier,answer,options)
select v.id,v.subject,v.tier,p.answer,p.options from (values\n"""+',\n'.join(rows)+") v(id,subject,tier) join aa_league.weekly_pool p on p.id=v.id and p.subject=v.subject;\n"
rows=[]
for q in auth.values():
 rows.append('('+','.join([lit(q['id']),lit(q['subject']),str(q['tier']),lit(q['answer']),'array['+','.join(map(lit,q['options']))+']::text[]'])+')')
seed+='insert into aa_league.millionaire_catalog(id,subject,tier,answer,options) values\n'+',\n'.join(rows)+';\n'
seed+="do $$begin assert (select count(*) from aa_league.millionaire_catalog)="+str(sum(map(len,cat['profiles']['20'].values())))+"; end$$;"
s=(root/'tools/millionaire-schema-252.sql').read_text().replace('-- CATALOG_SEED',seed)
(root/'tools/millionaire-migration-preview.sql').write_text(s)
