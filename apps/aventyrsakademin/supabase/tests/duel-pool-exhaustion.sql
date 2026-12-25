-- CI-only synthetic exhausted tiebreak pool. All rows rolled back.
begin;
do $test$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); g uuid:=gen_random_uuid(); u uuid:=gen_random_uuid(); sess uuid:=gen_random_uuid(); mid uuid:=gen_random_uuid(); n int:=0; sid text; q aa_league.duel_questions%rowtype; r jsonb;
begin
 insert into auth.users(id,is_anonymous) values(u,true);
 insert into auth.sessions(id,user_id) values(sess,u);
 insert into aa_league.groups(id,name,invite_hash) values(g,'Synthetic exhausted pool',sha256(convert_to(g::text,'UTF8')));
 insert into aa_league.members(id,group_id,name,avatar,access_hash) values(a,g,'A','🦉',sha256(convert_to(a::text,'UTF8'))),(b,g,'B','🦉',sha256(convert_to(b::text,'UTF8')));
 insert into aa_league.devices(uid,member_id) values(u,b);
 insert into aa_league.duel_matches(id,group_id,challenger,opponent,invite_request,state,accepted_at,deadline) values(mid,g,a,b,gen_random_uuid(),'active',clock_timestamp(),clock_timestamp()+interval '48 hours');
 insert into aa_league.duel_slots values(a,mid),(b,mid);
 for sid in select subject from (values('matte'),('logik'),('engelska'),('allmanbildning'),('geografi'),('historia'),('fysik'),('kemi'),('biologi'),('samhallskunskap')) s(subject) loop
  n:=n+1;assert aa_league.duel_pick(mid,n,(n+1)/2,sid);
 end loop;
 assert aa_league.duel_pick(mid,11,3,null);assert aa_league.duel_pick(mid,12,4,null);n:=12;
 while aa_league.duel_pick(mid,n+1,5,null) loop n:=n+1;end loop;
 assert (select count(distinct family_key) from aa_league.duel_questions where match_id=mid and tier=5)=100;
 insert into aa_league.duel_answers(match_id,member_id,position,request_id,selected,correct)
 select mid,a,position,gen_random_uuid(),answer,true from aa_league.duel_questions where match_id=mid;
 insert into aa_league.duel_answers(match_id,member_id,position,request_id,selected,correct)
 select mid,b,position,gen_random_uuid(),answer,true from aa_league.duel_questions where match_id=mid and position<n;
 select * into q from aa_league.duel_questions where match_id=mid and position=n;
 execute 'set local role authenticated';
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',sess,'is_anonymous',true,'role','authenticated')::text,true);
 r:=public.aa_duel('answer',jsonb_build_object('member',b,'match',mid,'position',n,'question',q.question_id,'selected',q.answer,'request',gen_random_uuid()));
 assert r->'match'->>'state'='cancelled' and r->'match'->>'reason'='pool_exhausted' and r->'match'->'rating'='null'::jsonb;
 reset role;
 assert not exists(select 1 from aa_league.duel_rating_receipts where match_id=mid);
 assert not exists(select 1 from aa_league.duel_slots where match_id=mid);
 assert not exists(select 1 from aa_league.duel_ratings where member_id in(a,b));
end $test$;
select 'PASS full highest-tier pool exhaustion: cancellation without rating' as result;
rollback;
