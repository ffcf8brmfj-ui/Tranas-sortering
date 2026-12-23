begin;
do $test$
declare m1 uuid:=gen_random_uuid();m2 uuid:=gen_random_uuid();g uuid:=gen_random_uuid();a jsonb;bad jsonb;rec jsonb;lev text;idx int;alt text;oldids text[];newids text[];i int;n int:=0;
begin
 assert (select count(*) from aa_league.levels)=100;
 assert (select count(*) from aa_league.questions where id like '%-r472' and review_kind='replacement')=244;
 assert (select count(*) from aa_league.questions q join aa_league.questions old on old.id=q.variant_of where q.id like '%-r472' and q.answer=old.answer and old.level_id=q.level_id)=244;
 assert (select count(*) from aa_league.questions q where not exists(select 1 from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement'))=1196;
 assert (select count(*) from aa_league.questions where variant_of is null)=1100;
 assert (select count(*) from aa_league.questions where review_kind='variant')=96;
 assert (select count(*) from aa_league.questions where review_kind='replacement' and id like '%-r47')=9;
 assert (select count(*) from aa_league.weekly_pool)=1449;n:=n+5;
 assert (select count(*) from aa_league.questions q join aa_league.questions b on b.id=q.variant_of where b.level_id=q.level_id and b.variant_of is null and (q.id like '%-r47' or q.id like '%-a47'))=105;
 assert (select count(*) from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id where q.answer=p.answer and q.options=p.options)=1449;n:=n+2;
 insert into aa_league.groups(id,name,invite_hash) values(g,'Syntetisk distraktortest',sha256(convert_to(g::text,'UTF8')));
 insert into aa_league.members(id,group_id,name,avatar,access_hash) values(m1,g,'Legacy','🦁',sha256(convert_to(m1::text,'UTF8'))),(m2,g,'Rev247','🦊',sha256(convert_to(m2::text,'UTF8')));
 -- Old original slot arrays and queued receipts remain valid.
 -- New player uses same-slot variants and corrections (including checkpoint slots).
 for idx in 1..8 loop
  lev:='adult-geografi-'||lpad(idx::text,2,'0');
  select jsonb_agg(jsonb_build_object('id',q.id,'selected',q.answer) order by z.pos) into a
   from aa_league.levels l cross join unnest(l.practice||l.diagnostic) with ordinality z(id,pos)
   join aa_league.questions q on q.id=z.id where l.id=lev;
  perform aa_league.receipt(m1,jsonb_build_object('level',lev,'answers',a));
  select jsonb_agg(jsonb_build_object('id',q.id,'selected',q.answer) order by z.pos) into a
   from aa_league.levels l cross join unnest(l.practice||l.diagnostic) with ordinality z(id,pos)
   join aa_league.questions q on q.id=coalesce((select v.id from aa_league.questions v where v.variant_of=z.id and v.review_kind='replacement'),z.id) where l.id=lev;
  if idx=1 then
   -- Variant belonging to slot four cannot be supplied in slot one.
   bad:=jsonb_set(a,'{0}',a->3);
   begin perform aa_league.receipt(m2,jsonb_build_object('level',lev,'answers',bad));raise exception 'Wrong slot accepted';exception when invalid_parameter_value then n:=n+1;end;
   bad:=jsonb_set(a,'{0,selected}','"not an option"');
   begin perform aa_league.receipt(m2,jsonb_build_object('level',lev,'answers',bad));raise exception 'Wrong option accepted';exception when invalid_parameter_value then n:=n+1;end;
  end if;
  rec:=jsonb_build_object('level',lev,'answers',a);
  perform aa_league.receipt(m2,rec);
  perform aa_league.receipt(m2,rec);
 end loop;
 assert (select count(*) from aa_league.points where member_id=m1)=8;
 assert (select count(*) from aa_league.points where member_id=m2)=8;
 assert (select sum(stars) from aa_league.points where member_id=m1)=(select sum(stars) from aa_league.points where member_id=m2);
 assert (select sum(stars) from aa_league.points where member_id=m2)=58;n:=n+4;
 -- Explicit replacement of a diagnostic question can be verified at its old checkpoint.
 for idx in 1..12 loop
  lev:='adult-allmanbildning-'||lpad(idx::text,2,'0');
  select jsonb_agg(jsonb_build_object('id',q.id,'selected',q.answer) order by z.pos) into a
   from aa_league.levels l cross join unnest(l.practice||l.diagnostic) with ordinality z(id,pos)
   join aa_league.questions q on q.id=z.id where l.id=lev;
  perform aa_league.receipt(m1,jsonb_build_object('level',lev,'answers',a));
  select jsonb_agg(jsonb_build_object('id',q.id,'selected',q.answer) order by z.pos) into a
   from aa_league.levels l cross join unnest(l.practice||l.diagnostic) with ordinality z(id,pos)
   join aa_league.questions q on q.id=coalesce((select v.id from aa_league.questions v where v.variant_of=z.id and v.review_kind='replacement'),z.id) where l.id=lev;
  if idx=12 then
   assert exists(select 1 from jsonb_array_elements(a) x where x->>'id'='adult-allmanbildning-11-q07-r47');
   assert exists(select 1 from aa_league.questions where id='adult-allmanbildning-11-q10-r472' and options @> array['Ragnar Östberg','Ivar Tengbom','Carl Westman','Gunnar Asplund']);
   bad:=jsonb_set(a,'{6}',a->7);
   begin perform aa_league.receipt(m2,jsonb_build_object('level',lev,'answers',bad));raise exception 'Wrong diagnostic slot accepted';exception when invalid_parameter_value then n:=n+1;end;
  end if;
  perform aa_league.receipt(m2,jsonb_build_object('level',lev,'answers',a));
 end loop;
 assert (select sum(p.stars) from aa_league.points p join aa_league.levels l on l.id=p.level_id where p.member_id=m2 and l.subject='allmanbildning')=87;
 assert (select sum(p.stars) from aa_league.points p join aa_league.levels l on l.id=p.level_id where p.member_id=m1 and l.subject='allmanbildning')=87;n:=n+3;
 -- Old week is precisely the legacy algorithm, including original ID order.
 select array_agg(id order by md5('2026-12-21:'||subject),subject) into oldids from
 (select p.id,p.subject,row_number() over(partition by p.subject order by md5('weekly-v1:'||p.id),p.id) r from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id where q.variant_of is null) x where r=1;
 assert aa_league.weekly_question_ids(date '2026-12-21')=oldids;
 newids:=aa_league.weekly_question_ids(date '2026-12-28');
 assert cardinality(newids)=10 and not newids&&oldids;
 assert (select count(distinct subject) from aa_league.weekly_pool where id=any(newids))=10;
 assert (select count(distinct qid) from generate_series(0,51) s(i) cross join lateral unnest(aa_league.weekly_question_ids(date '2026-12-21'+7*s.i)) q(qid))=520;n:=n+4;
 assert not exists(select 1 from generate_series(0,103) s(i) cross join lateral unnest(aa_league.weekly_question_ids(date '2026-12-28'+7*s.i)) q(qid) join aa_league.questions r on r.variant_of=q.qid and r.review_kind='replacement');n:=n+1;
 -- Persisted rounds take priority even if their question IDs predate the change.
 insert into aa_league.weekly_rounds(week,question_ids) values(date '2030-01-07',oldids) on conflict do nothing;
 assert aa_league.weekly_question_ids(date '2030-01-07')=(select question_ids from aa_league.weekly_rounds where week=date '2030-01-07');n:=n+1;
 assert not has_table_privilege('authenticated','aa_league.questions','select');
 assert not has_table_privilege('authenticated','aa_league.weekly_pool','select');
 assert not has_function_privilege('authenticated','aa_league.receipt(uuid,jsonb)','execute');n:=n+3;
 raise notice 'Adult revision checks: %',n;
end $test$;
select 'Distractor revision SQL checks passed' as result;
rollback;
