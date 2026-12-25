"""Align server family selection with reviewed concept aliases and rotate weekly groups.
Draft must follow the adult and game catalog revision SQLs."""
import json,re,pathlib,collections
root=pathlib.Path(__file__).resolve().parents[1]
cat=json.loads((root/'millionaire-catalog-v1.json').read_text())
aliases=json.loads(re.search(r'const reviewedConceptAliases259=(\{.*?\});',(root/'millionaire-engine.js').read_text()).group(1))
def lit(s):return "'"+s.replace("'","''")+"'"
mapping=[]
for grade,subjects in cat['profiles'].items():
 for sid,items in subjects.items():
  parent={}
  def find(x):
   if x not in parent:parent[x]=x
   if parent[x]!=x:parent[x]=find(parent[x])
   return parent[x]
  def join(a,b):
   a,b=find(a),find(b)
   if a!=b:parent[max(a,b)]=min(a,b)
  for i,t,g in items:
   if i in aliases:join(g,'review:'+aliases[i])
  for g in sorted({g for i,t,g in items}):
   if g in parent and find(g)!=g:mapping.append((grade,sid,g,find(g)))
assert mapping and not any(g=='20' for g,*_ in mapping)
print("""-- Draft: apply after 2.59 adult and game catalog revision in the same transaction.
create table aa_private.fm_concept_alias_259(
 grade smallint not null,subject text not null,raw_key text not null,concept_key text not null,
 primary key(grade,subject,raw_key));
alter table aa_private.fm_concept_alias_259 enable row level security;
revoke all on aa_private.fm_concept_alias_259 from public,anon,authenticated;
insert into aa_private.fm_concept_alias_259 values""")
print(',\n'.join('('+','.join([g,lit(s),lit(raw),lit(c)])+')' for g,s,raw,c in mapping)+';')
print("""
create function aa_private.fm_concept_259(g smallint,s text,k text)
returns text language sql stable set search_path='' as $$
 select coalesce((select concept_key from aa_private.fm_concept_alias_259 a where (a.grade,a.subject,a.raw_key)=(g,s,k)),k)
$$;
revoke all on function aa_private.fm_concept_259(smallint,text,text) from public,anon,authenticated;
""")
s=(root/'tools/quality-game-revision-259.sql').read_text()
fn=re.search(r'create or replace function aa_private.fm_api\(.*?\nend \$\$;',s,re.S).group()
fn=fn.replace('select x.subject,x.family_key,count(*) n','select x.subject,aa_private.fm_concept_259(x.grade,x.subject,x.family_key) family_key,count(*) n')
fn=fn.replace('and h.family_key=x.family_key','and h.family_key=aa_private.fm_concept_259(x.grade,x.subject,x.family_key)').replace('and p.family_key=x.family_key','and p.family_key=aa_private.fm_concept_259(x.grade,x.subject,x.family_key)')
assert fn.count('aa_private.fm_concept_259(')==4
print(fn)
print("""
-- Legacy week and frozen rows retain exactly the same lookup semantics. New weeks
-- rotate one concept per subject before returning to it; within that concept, variants rotate.
create or replace function aa_league.weekly_question_ids(w date) returns text[]
language sql stable set search_path='' as $$
 with legacy as (
  select p.id,p.subject,row_number() over(partition by p.subject order by md5('weekly-v1:'||p.id),p.id) n,
    count(*) over(partition by p.subject) c
  from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id where q.variant_of is null
 ), eligible as (
  select p.id,p.subject,d.family_key
  from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id
  join aa_league.duel_catalog d on d.source_id=p.id and d.active and d.subject=p.subject
  where not exists(select 1 from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement')
  and not exists(select 1 from aa_league.quality_superseded_259 x where x.old_id=q.id)
 ), concept_groups as (
  select subject,family_key,row_number() over(partition by subject order by md5('weekly-259-group:'||family_key),family_key) n,
   count(*) over(partition by subject) c
  from (select distinct subject,family_key from eligible) a
 ), variants as (
  select id,subject,family_key,row_number() over(partition by subject,family_key order by md5('weekly-259-item:'||id),id) n,
   count(*) over(partition by subject,family_key) c from eligible
 ), picked as (
  select id,subject from legacy where w<date '2026-12-28' and n=1+(((w-date '2026-12-21')/7%c)+c)%c
  union all
  select v.id,v.subject from concept_groups g join variants v using(subject,family_key)
   where w>=date '2026-12-28' and g.n=1+((w-date '2026-12-28')/7%g.c)
    and v.n=1+((w-date '2026-12-28')/7/g.c%v.c)
 )
 select coalesce((select question_ids from aa_league.weekly_rounds where week=w),
    (select array_agg(id order by md5(w::text||':'||subject),subject) from picked))
$$;
""")
