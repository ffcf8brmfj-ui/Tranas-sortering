"""Reproducibly seed only new adult entries. No changes to existing rows."""
import json
from pathlib import Path
root=Path(__file__).resolve().parents[1]
cat=json.loads((root/'millionaire-catalog-v1.json').read_text())
assert cat['revision']=='2.55'
new=[q for q in cat['authored'] if q.get('grade')==20 and q['source']=='new-authored-2.55']
assert len(new)==40
def lit(x):return "'"+x.replace("'","''")+"'"
rows=['('+','.join([lit(q['id']),lit(q['subject']),str(q['tier']),lit(q['answer']),'array['+','.join(map(lit,q['options']))+']::text[]'])+')' for q in new]
sql="""-- 2.55: add only new adult questions. Preserve old IDs and all records.
do $$begin assert (select count(*) from aa_league.millionaire_catalog)=1588; end$$;
insert into aa_league.millionaire_catalog(id,subject,tier,answer,options) values
"""+',\n'.join(rows)+""";
do $$begin
 assert (select count(*) from aa_league.millionaire_catalog)=1628;
 assert (select count(*) from aa_league.questions)=1778;
 assert (select count(*) from aa_league.weekly_pool)=1778;
 assert not exists(select subject,tier from aa_league.millionaire_catalog where id like 'mil-255-%' group by subject,tier having count(*)<>2);
end$$;
"""
(root/'tools/millionaire-255-migration-preview.sql').write_text(sql)
