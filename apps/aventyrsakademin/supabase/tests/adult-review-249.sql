begin;
-- Only read production data; all assertions run inside a rolled-back transaction.
do $$ begin
  assert (select count(*) from aa_league.questions)=1554;
  assert (select count(*) from aa_league.weekly_pool)=1554;
  assert (select count(*) from aa_league.questions q join aa_league.questions b on b.id=q.variant_of where q.id like '%-r49' and q.review_kind='replacement' and b.variant_of is null and q.level_id=b.level_id)=105;
  assert (select count(*) from aa_league.questions q where q.id like '%-r49' and exists(select from aa_league.questions r where r.variant_of=q.variant_of and r.review_kind='replacement' and r.id<>q.id))=0;
  assert (select count(*) from aa_league.weekly_pool p join aa_league.questions q on q.id=p.id join aa_league.levels l on l.id=q.level_id where p.answer=q.answer and p.options=q.options and p.subject=l.subject)=1554;
  assert (select count(*) from aa_league.questions q where not exists(select 1 from aa_league.questions r where r.variant_of=q.id and r.review_kind='replacement'))=1196;
end $$;
do $$ begin
  assert (select count(*) from aa_league.questions where id like 'adult-engelska-%-r49')=82;
  assert (select count(*) from aa_league.questions where id like 'adult-logik-%-r49')=23;
  assert not exists(select from aa_league.weekly_rounds w where aa_league.weekly_question_ids(w.week) is distinct from w.question_ids);
  assert not exists (
    select from generate_series(date '2026-12-28',date '2027-12-20',interval '7 days') w
    where cardinality(aa_league.weekly_question_ids(w::date))<>10
      or (select count(distinct p.subject) from aa_league.weekly_pool p where p.id=any(aa_league.weekly_question_ids(w::date)))<>10
  );
  -- New rounds select only active questions; frozen rounds are deliberately exempt.
  assert not exists (
    select from generate_series(date '2026-12-28',date '2027-12-20',interval '7 days') w
    cross join lateral unnest(aa_league.weekly_question_ids(w::date)) as picked(question_id)
    join aa_league.questions r on r.variant_of=picked.question_id and r.review_kind='replacement'
    where not exists(select from aa_league.weekly_rounds f where f.week=w::date)
  );
  assert (select count(distinct picked.question_id) from generate_series(date '2026-12-28',date '2027-12-20',interval '7 days') w cross join lateral unnest(aa_league.weekly_question_ids(w::date)) as picked(question_id))=520;
end $$;
select 'adult-review-249 assertions passed' as result;
rollback;
