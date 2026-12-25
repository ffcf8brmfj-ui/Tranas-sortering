"""Generate draft SQL for existing private selectors. Never mutate old snapshots."""
from pathlib import Path
import json,re
root=Path(__file__).resolve().parents[1]
def extract(file,name):
 s=(root/file).read_text()
 m=re.search(r'create function '+re.escape(name)+r'\(.*?\nend \$\$;',s,re.S)
 assert m,name
 return m.group().replace('create function','create or replace function',1)
duel=extract('tools/duel-schema-256.sql','aa_league.duel_pick')
old=''' from aa_league.duel_catalog c
 where c.tier=wanted_tier'''
new=''' from aa_league.duel_catalog c
 left join (
   select q.family_key,count(*) n,max(p.accepted_at) last_at
   from (
     select m.id,m.accepted_at
     from aa_league.duel_matches m join aa_league.duel_matches current_match on current_match.id=mid
     where m.id<>mid and m.group_id=current_match.group_id
       and m.accepted_at is not null
       and (m.challenger in(current_match.challenger,current_match.opponent)
         or m.opponent in(current_match.challenger,current_match.opponent))
     order by m.accepted_at desc,m.id limit 20
   ) p join aa_league.duel_questions q on q.match_id=p.id
   group by q.family_key
 ) history on history.family_key=c.family_key
 where c.tier=wanted_tier'''
assert old in duel
duel=duel.replace(old,new).replace(' order by random() limit 1;',' order by coalesce(history.n,0),history.last_at nulls first,random() limit 1;')
family=extract('tools/family-schema-257.sql','aa_private.fm_api')
old='''   ), subjects as (select used.subject,sum(n) n from used group by 1)
   select x.* into c from aa_private.fm_catalog x left join used h on h.subject=x.subject and h.family_key=x.family_key
   left join subjects s on s.subject=x.subject where x.grade=who.grade
   order by coalesce(h.n,0),coalesce(s.n,0),random() limit 1;'''
new='''   ), subjects as (select used.subject,sum(n) n from used group by 1),
   prior as (
    select x.subject,x.family_key,count(*) n,max(x.asked_at) last_at
    from aa_private.fm_questions x
    where x.family_id=f and x.actor_kind=who.actor_kind and x.actor_id=who.actor_id
      and x.grade=who.grade and x.week>=monday-56 and x.week<monday
    group by 1,2
   )
   select x.* into c from aa_private.fm_catalog x left join used h on h.subject=x.subject and h.family_key=x.family_key
   left join subjects s on s.subject=x.subject
   left join prior p on p.subject=x.subject and p.family_key=x.family_key where x.grade=who.grade
   order by coalesce(h.n,0),coalesce(p.n,0),coalesce(s.n,0),p.last_at nulls first,random() limit 1;'''
assert old in family
family=family.replace(old,new)
# Keep private function signatures, security definer status and original search_path.
# Replace only the catalog query, never auth or scoring.
rows=json.loads((root/'tools/quality-explanation-review-259.json').read_text())['edits']
def lit(s):return "'"+s.replace("'","''")+"'"
values=',\n'.join('('+','.join(map(lit,[x['id'],x['question'],x['answer'],x['oldExplanation'],x['newExplanation']]))+')' for x in rows)
# Family uses ID prefix, but some catalog entries use alternative IDs; match the exact prompt, answer and old explanation as a second guard.
print('-- 2.59 draft; isolated CI until release approval. No updates of question snapshots or scores.')
print(duel+'\n'+family)
# separate, exact-prompt catalog updates; adult and child sources may have intentional mirrored IDs
for table,key in [('aa_league.duel_catalog','c.source_id=e.id'),('aa_private.fm_catalog',"c.id='fm-'||e.id")]:
 print(f"""with edits(id,prompt,answer,old_explanation,new_explanation) as (values
{values}
)
update {table} c set explanation=e.new_explanation
from edits e where {key} and c.prompt=e.prompt and c.answer=e.answer and c.explanation=e.old_explanation;""")
# Weekly IDs are frozen in weekly_rounds; never change explanations belonging to any already-created round.
print(f"""with edits(id,prompt,answer,old_explanation,new_explanation) as (values
{values}
)
update aa_league.weekly_pool c set explanation=e.new_explanation
from edits e where c.id=e.id and c.prompt=e.prompt and c.answer=e.answer and c.explanation=e.old_explanation
and not exists(select 1 from aa_league.weekly_rounds r where c.id=any(r.question_ids));""")
