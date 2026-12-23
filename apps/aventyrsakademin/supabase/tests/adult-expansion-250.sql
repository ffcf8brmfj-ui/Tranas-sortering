begin;
do $$ begin
  assert (select count(*) from aa_league.questions)=1746;
  assert (select count(*) from aa_league.weekly_pool)=1746;
  assert (select count(*) from aa_league.questions q join aa_league.questions b on b.id=q.variant_of join aa_league.levels l on l.id=q.level_id where q.id like '%-a50' and q.review_kind='variant' and b.variant_of is null and q.level_id=b.level_id and b.id=any(l.practice))=192;
  assert (select count(distinct variant_of) from aa_league.questions where id like '%-a50')=192;
  assert (select count(*) from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id join aa_league.levels l on l.id=q.level_id where p.answer=q.answer and p.options=q.options and p.subject=l.subject)=1746;
  assert (select count(*) from aa_league.questions q where not exists(select 1 from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement'))=1388;
  assert (select count(*) from aa_league.levels)=100;
  assert (select count(*) from aa_league.levels where cardinality(diagnostic)=5)=24;
end $$;
do $test$
declare m1 uuid:=gen_random_uuid();m2 uuid:=gen_random_uuid();g uuid:=gen_random_uuid();a jsonb;bad jsonb;rec jsonb;lev text;sid text;idx int;n int:=0;
begin
 assert (select count(*) from aa_league.questions where review_kind='variant')=288;
 assert (select count(*) from (select level_id from aa_league.questions where id like '%-a50' group by level_id having count(*)=4) x)=48;
 insert into aa_league.groups(id,name,invite_hash) values(g,'Syntetisk expansionstest',sha256(convert_to(g::text,'UTF8')));
 insert into aa_league.members(id,group_id,name,avatar,access_hash) values(m1,g,'Legacy','🦁',sha256(convert_to(m1::text,'UTF8'))),(m2,g,'Rev250','🦊',sha256(convert_to(m2::text,'UTF8')));
 foreach sid in array array['geografi','historia','fysik','kemi','biologi','samhallskunskap'] loop
  for idx in 1..8 loop
   lev:='adult-'||sid||'-'||lpad(idx::text,2,'0');
   select jsonb_agg(jsonb_build_object('id',q.id,'selected',q.answer) order by z.pos) into a
   from aa_league.levels l cross join unnest(l.practice||l.diagnostic) with ordinality z(id,pos)
   join aa_league.questions q on q.id=z.id where l.id=lev;
   perform aa_league.receipt(m1,jsonb_build_object('level',lev,'answers',a));
   select jsonb_agg(jsonb_build_object('id',q.id,'selected',q.answer) order by z.pos) into a
   from aa_league.levels l cross join unnest(l.practice||l.diagnostic) with ordinality z(id,pos)
   join aa_league.questions q on q.id=coalesce((select v.id from aa_league.questions v where v.variant_of=z.id and v.id like '%-a50'),z.id) where l.id=lev;
   assert (select count(*) from jsonb_array_elements(a) x where x->>'id' like '%-a50')=4;
   if idx=1 then
    bad:=jsonb_set(a,'{0}',a->1);
    begin perform aa_league.receipt(m2,jsonb_build_object('level',lev,'answers',bad));raise exception 'Wrong slot accepted';exception when invalid_parameter_value then n:=n+1;end;
    bad:=jsonb_set(a,'{1,selected}','"not an option"');
    begin perform aa_league.receipt(m2,jsonb_build_object('level',lev,'answers',bad));raise exception 'Wrong option accepted';exception when invalid_parameter_value then n:=n+1;end;
   end if;
   rec:=jsonb_build_object('level',lev,'answers',a);
   perform aa_league.receipt(m2,rec);
   perform aa_league.receipt(m2,rec);
  end loop;
 end loop;
 assert n=12;
 assert (select count(*) from aa_league.points where member_id=m1)=48;
 assert (select count(*) from aa_league.points where member_id=m2)=48;
 assert (select sum(stars) from aa_league.points where member_id=m1)=348;
 assert (select sum(stars) from aa_league.points where member_id=m2)=348;
 -- All existing frozen rounds retain absolute priority, and their original content.
 assert not exists(select from aa_league.weekly_rounds w where aa_league.weekly_question_ids(w.week) is distinct from w.question_ids);
 assert not exists(select from generate_series(0,51) s(i)
  where cardinality(aa_league.weekly_question_ids(date '2026-12-28'+7*s.i))<>10
  or (select count(distinct p.subject) from aa_league.weekly_pool p where p.id=any(aa_league.weekly_question_ids(date '2026-12-28'+7*s.i)))<>10);
 assert not exists(select from generate_series(0,51) s(i) cross join lateral unnest(aa_league.weekly_question_ids(date '2026-12-28'+7*s.i)) picked(qid)
  join aa_league.questions r on r.variant_of=picked.qid and r.review_kind='replacement'
  where not exists(select from aa_league.weekly_rounds f where f.week=date '2026-12-28'+7*s.i));
 assert (select count(distinct qid) from generate_series(0,51) s(i) cross join lateral unnest(aa_league.weekly_question_ids(date '2026-12-28'+7*s.i)) picked(qid))=520;
 assert not has_table_privilege('authenticated','aa_league.questions','select');
 assert not has_table_privilege('authenticated','aa_league.weekly_pool','select');
 assert not has_function_privilege('authenticated','aa_league.receipt(uuid,jsonb)','execute');
end $test$;
select 'adult-expansion-250 assertions passed' as result;
rollback;
