-- New private records only. No updates to existing league, weekly or wallet rows.
create table aa_league.millionaire_catalog (
 id text primary key, subject text not null, tier integer not null check(tier between 1 and 5),
 answer text not null, options text[] not null check(cardinality(options)=4 and answer=any(options))
);
create table aa_league.millionaire_best (
 member_id uuid not null references aa_league.members(id) on delete cascade,
 mode text not null, score integer not null check(score between 0 and 1000000),
 lines integer not null check(lines between 0 and 3),
 max_correct integer not null check(max_correct between 0 and 15),
 primary key(member_id,mode)
);
alter table aa_league.millionaire_catalog enable row level security;
alter table aa_league.millionaire_best enable row level security;
revoke all on aa_league.millionaire_catalog,aa_league.millionaire_best from public,anon,authenticated;
-- CATALOG_SEED
create function aa_league.millionaire_action(p_action text,p_payload jsonb)
returns jsonb language plpgsql security definer set search_path='' as $func$
declare
 mid uuid; gid uuid; pname text; selected_mode text; ids jsonb; answers jsonb; used jsonb; reason text;
 i int; n int; right_count int:=0; line_count int; result_score int;
 q aa_league.millionaire_catalog%rowtype; picked text; isright boolean; data jsonb;
 tiers int[]:=array[1,1,1,2,2,3,3,3,3,4,4,4,5,5,5];
 scores int[]:=array[100,250,600,1200,2500,5000,9000,15000,25000,45000,80000,140000,250000,500000,1000000];
begin
 if auth.uid() is null then raise insufficient_privilege using message='League membership required';end if;
 select m.id,m.group_id,m.name into mid,gid,pname from aa_league.devices d
 join aa_league.members m on m.id=d.member_id where d.uid=auth.uid();
 if mid is null then raise insufficient_privilege using message='League membership required';end if;
 if p_action='identity' then
  return jsonb_build_object('member',mid,'name',pname,'earned',coalesce((
   select jsonb_object_agg(b.mode||':'||v.step,v.reward) from aa_league.millionaire_best b
   cross join (values(5,1),(10,2),(15,3)) v(step,reward) where b.member_id=mid and b.max_correct>=v.step),'{}'::jsonb));
 end if;
 if jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>35000 then raise invalid_parameter_value;end if;
 selected_mode:=p_payload->>'mode';
 if selected_mode is null or (selected_mode<>'mixed' and not exists(select 1 from aa_league.millionaire_catalog c where c.subject=selected_mode)) then raise invalid_parameter_value;end if;
 if p_action='submit' then
  ids:=p_payload->'ids'; answers:=p_payload->'answers'; used:=p_payload->'lines'; reason:=p_payload->>'reason';
  if jsonb_typeof(ids) is distinct from 'array' or jsonb_typeof(answers) is distinct from 'array' or jsonb_typeof(used) is distinct from 'array' or reason is null or reason not in ('win','wrong','timeout','cashout') then raise invalid_parameter_value;end if;
  n:=jsonb_array_length(answers);line_count:=jsonb_array_length(used);
  if jsonb_array_length(ids)<>15 or n>15 or line_count>3 or
   (select count(distinct value) from jsonb_array_elements_text(ids))<>15 or
   (select count(distinct value) from jsonb_array_elements_text(used))<>line_count or
   exists(select 1 from jsonb_array_elements_text(used) where value not in ('halve','hint','swap')) then raise invalid_parameter_value;end if;
  for i in 1..15 loop
   select * into q from aa_league.millionaire_catalog c where c.id=ids->>(i-1);
   if not found or q.tier<>tiers[i] or (selected_mode<>'mixed' and q.subject<>selected_mode) then raise invalid_parameter_value;end if;
   if i<=n then
    if jsonb_typeof(answers->(i-1)) is distinct from 'object' or answers->(i-1)->>'id' is distinct from q.id then raise invalid_parameter_value;end if;
    picked:=answers->(i-1)->>'selected';
    if picked is null or (not(picked=any(q.options)) and not(reason='timeout' and i=n and picked='Tiden gick ut')) then raise invalid_parameter_value;end if;
    isright:=picked=q.answer;
    if isright then right_count:=right_count+1;
    elsif i<>n or reason not in ('wrong','timeout') then raise invalid_parameter_value;end if;
   end if;
  end loop;
  if (reason='win' and (n<>15 or right_count<>15)) or
     (reason='cashout' and (n<>right_count or n=15)) or
     (reason in ('wrong','timeout') and (n=0 or right_count<>n-1)) or
     (reason='timeout' and answers->(n-1)->>'selected'<>'Tiden gick ut') or
     (reason='wrong' and answers->(n-1)->>'selected'='Tiden gick ut') then raise invalid_parameter_value;end if;
  result_score:=case when reason in ('wrong','timeout') then case when right_count>=10 then scores[10] when right_count>=5 then scores[5] else 0 end else coalesce(scores[right_count],0) end;
  insert into aa_league.millionaire_best as b(member_id,mode,score,lines,max_correct)
   values(mid,selected_mode,result_score,line_count,right_count)
  on conflict(member_id,mode) do update set
   score=greatest(b.score,excluded.score),
   lines=case when excluded.score>b.score then excluded.lines when excluded.score=b.score then least(b.lines,excluded.lines) else b.lines end,
   max_correct=greatest(b.max_correct,excluded.max_correct);
  return jsonb_build_object('score',result_score,'correct',right_count,'lines',line_count,'earned',coalesce((
   select jsonb_object_agg(b.mode||':'||v.step,v.reward) from aa_league.millionaire_best b
   cross join (values(5,1),(10,2),(15,3)) v(step,reward) where b.member_id=mid and b.max_correct>=v.step),'{}'::jsonb));
 elsif p_action='board' then
  select coalesce(jsonb_agg(jsonb_build_object('name',m.name,'score',b.score,'lines',b.lines) order by b.score desc,b.lines,m.name),'[]'::jsonb)
  into data from aa_league.millionaire_best b join aa_league.members m on m.id=b.member_id
  where m.group_id=gid and b.mode=selected_mode;
  return data;
 else raise invalid_parameter_value;end if;
end $func$;
revoke all on function aa_league.millionaire_action(text,jsonb) from public,anon,authenticated;
grant execute on function aa_league.millionaire_action(text,jsonb) to authenticated;
create function public.aa_millionaire(p_action text,p_payload jsonb default '{}'::jsonb)
returns jsonb language sql security invoker set search_path='' as $$select aa_league.millionaire_action(p_action,p_payload)$$;
revoke all on function public.aa_millionaire(text,jsonb) from public,anon,authenticated;
grant execute on function public.aa_millionaire(text,jsonb) to authenticated;
