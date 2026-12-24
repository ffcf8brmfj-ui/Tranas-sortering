"""Generate additive migration, never change any previously registered question."""
from pathlib import Path
import json
root=Path(__file__).resolve().parents[1]
cat=json.loads((root/'millionaire-catalog-v1.json').read_text())
assert cat['revision']=='2.53'
new=[q for q in cat['authored'] if q['source']=='new-authored-2.53']
assert len(new)==120
def lit(x):return "'"+x.replace("'","''")+"'"
rows=['('+','.join([lit(q['id']),lit(q['subject']),str(q['tier']),lit(q['answer']),'array['+','.join(map(lit,q['options']))+']::text[]'])+')' for q in new]
sql="""-- 2.53: add new rows only; preserve all old question/leaderboard IDs.
do $$begin assert (select count(*) from aa_league.millionaire_catalog)=1468; end$$;
insert into aa_league.millionaire_catalog(id,subject,tier,answer,options) values
"""+',\n'.join(rows)+""";
do $$begin
 assert (select count(*) from aa_league.millionaire_catalog)=1588;
 assert (select count(*) from aa_league.questions)=1778;
 assert (select count(*) from aa_league.weekly_pool)=1778;
 assert not exists(select subject,tier from aa_league.millionaire_catalog where id like 'mil-253-%' group by subject,tier having count(*)<>4);
end$$;
"""
(root/'tools/millionaire-253-migration-preview.sql').write_text(sql)
