"""Add replacement rows without invalidating old game proof/snapshots. Draft only."""
import json,re,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
def load(f): return json.loads((root/f).read_text())
def lit(s):return "'"+s.replace("'","''")+"'"
def arr(xs):return 'array['+','.join(map(lit,xs))+']'
rows=load('tools/quality-catalog-plan-259.json')['rows']
edits={r['replaces']:r for f in ['quality-distractor-review-259.json','quality-math-replacements-259.json','quality-fact-review-259.json'] for r in load('tools/'+f)['edits']}
exps={r['id']:r for r in load('tools/quality-explanation-review-259.json')['edits']}
print("""-- Draft: run in transaction; after separate server/league revisions, before new client activated.
alter table aa_league.duel_catalog add column active boolean not null default true;
alter table aa_private.fm_catalog add column active boolean not null default true;
create temporary table quality_game_edits_259(
 grade smallint,old_id text,new_id text,subject text,tier integer,old_group text,new_group text,old_prompt text,old_answer text,old_options text[],new_prompt text,new_answer text,new_options text[],explanation text,family boolean,adult boolean,primary key(grade,old_id),unique(grade,new_id)
) on commit drop;
insert into quality_game_edits_259 values""")
values=[]
for r in rows:
 if not (r['family'] or r['duel']):continue
 e=edits[r['oldId']];why=e['explanation'];p=exps.get(r['oldId'])
 if p and (r['newPrompt'],r['newAnswer'],why)==(p['question'],p['answer'],p['oldExplanation']):why=p['newExplanation']
 values.append('('+','.join([str(r['grade']),lit(r['oldId']),lit(r['newId']),lit(r['subject']),str(r['tier']),lit(r['oldGroup']),lit(r['newGroup']),lit(r['oldPrompt']),lit(r['oldAnswer']),arr(r['oldOptions']),lit(r['newPrompt']),lit(r['newAnswer']),arr(r['newOptions']),lit(why),str(r['family']).lower(),str(r['duel']).lower()])+')')
assert len(values)==81
print(',\n'.join(values)+';')
print("""
do $guard$
begin
 if exists(select from quality_game_edits_259 e left join aa_league.millionaire_catalog m on m.id=e.old_id
  left join aa_league.duel_catalog d on d.source_id=e.old_id where e.adult and
  (m.id is null or d.id is null or (m.subject,m.tier,m.answer,m.options) is distinct from (e.subject,e.tier,e.old_answer,e.old_options)
  or (d.subject,d.tier,d.family_key,d.prompt,d.answer,d.options) is distinct from (e.subject,e.tier,e.old_group,e.old_prompt,e.old_answer,e.old_options)))
 then raise exception 'Historical adult game catalog mismatch';end if;
 if exists(select from quality_game_edits_259 e left join aa_private.fm_catalog f on f.grade=e.grade and f.id='fm-'||e.old_id where e.family and
  (f.id is null or (f.subject,f.tier,f.family_key,f.prompt,f.answer,f.options) is distinct from (e.subject,e.tier,e.old_group,e.old_prompt,e.old_answer,e.old_options)))
 then raise exception 'Historical family catalog mismatch';end if;
end $guard$;
insert into aa_league.millionaire_catalog(id,subject,tier,answer,options)
select new_id,subject,tier,new_answer,new_options from quality_game_edits_259 where adult;
insert into aa_league.duel_catalog(id,source_id,subject,tier,family_key,prompt,options,answer,explanation)
select 'duel-'||new_id,new_id,subject,tier,new_group,new_prompt,new_options,new_answer,explanation from quality_game_edits_259 where adult;
insert into aa_private.fm_catalog(grade,id,subject,tier,family_key,prompt,options,answer,explanation)
select grade,'fm-'||new_id,subject,tier,new_group,new_prompt,new_options,new_answer,explanation from quality_game_edits_259 where family;
update aa_league.duel_catalog d set active=false from quality_game_edits_259 e where e.adult and d.source_id=e.old_id and d.active;
update aa_private.fm_catalog f set active=false from quality_game_edits_259 e where e.family and f.grade=e.grade and f.id='fm-'||e.old_id and f.active;""")
s=(root/'tools/quality-server-259.sql').read_text()
for name,old,new in [('aa_league.duel_pick','where c.tier=wanted_tier','where c.active and c.tier=wanted_tier'),('aa_private.fm_api','where x.grade=who.grade','where x.active and x.grade=who.grade')]:
 fn=re.search(r'create or replace function '+re.escape(name)+r'\(.*?\nend \$\$;',s,re.S).group()
 assert fn.count(old)==1
 print(fn.replace(old,new))
