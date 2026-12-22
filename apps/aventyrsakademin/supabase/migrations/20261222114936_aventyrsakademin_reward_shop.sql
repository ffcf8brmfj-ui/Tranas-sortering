-- Reuse wallet locks and authoritative accounting; optionally require the displayed offer.
create or replace function aa_private.aa_request_reward_scoped(p_reward uuid,p_key uuid,p_test boolean,p_price integer,p_title text)
returns uuid language plpgsql security definer set search_path='' as $$
declare p uuid; f uuid; r aa_private.aa_rewards%rowtype; existing aa_private.aa_reward_requests%rowtype; balance bigint; requestid uuid;
begin
 p:=aa_private.aa_paired_profile();
 select family_id into f from aa_private.aa_profiles where id=p for no key update;
 if not exists(select 1 from aa_private.aa_families where id=f and test_mode=p_test) then
  raise exception 'Wrong wallet scope' using errcode='42501';
 end if;
 perform 1 from aa_private.aa_devices where user_id=auth.uid() and profile_id=p and revoked_at is null for share;
 if not found then raise exception 'Device not paired' using errcode='42501';end if;
 select * into existing from aa_private.aa_reward_requests where profile_id=p and client_key=p_key;
 if found then
  if existing.reward_id<>p_reward then raise exception 'Request key already used';end if;
  return existing.id;
 end if;
 select * into r from aa_private.aa_rewards where id=p_reward and family_id=f and active for share;
 if not found then raise exception 'Reward unavailable' using errcode='42501';end if;
 if p_price is not null and (p_price<>r.price or p_title is distinct from r.title) then
  raise exception 'Offer changed' using errcode='22023';
 end if;
 select coalesce(sum(available_delta),0) into balance from aa_private.aa_star_transactions where profile_id=p;
 if balance<r.price then raise exception 'Insufficient available stars';end if;
 insert into aa_private.aa_reward_requests(profile_id,reward_id,client_key,reward_title,price)
 values(p,r.id,p_key,r.title,r.price) returning id into requestid;
 insert into aa_private.aa_star_transactions(profile_id,kind,amount,request_id)
 values(p,'reserve',r.price,requestid);
 return requestid;
end $$;
revoke all on function aa_private.aa_request_reward_scoped(uuid,uuid,boolean,integer,text) from public,anon,authenticated;
create or replace function aa_private.aa_request_reward(p_reward uuid,p_key uuid)
returns uuid language sql security definer set search_path='' as $$
 select aa_private.aa_request_reward_scoped(p_reward,p_key,false,null,null)
$$;
create or replace function aa_private.aa_test_request(p_reward uuid,p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
begin
 perform aa_private.aa_test_profile();
 return aa_private.aa_request_reward_scoped(p_reward,p_key,true,null,null);
end $$;
create or replace function aa_private.aa_shop_request(p_reward uuid,p_key uuid,p_price integer,p_title text)
returns uuid language plpgsql security definer set search_path='' as $$
begin
 if p_key is null or p_price is null or p_price<1 or p_title is null then raise exception 'Invalid offer' using errcode='22023';end if;
 return aa_private.aa_request_reward_scoped(p_reward,p_key,false,p_price,p_title);
end $$;
create or replace function public.aa_shop_request(p_reward uuid,p_key uuid,p_price integer,p_title text)
returns uuid language sql security invoker set search_path='' as $$
 select aa_private.aa_shop_request(p_reward,p_key,p_price,p_title)
$$;
-- Parent-only, paginated ledger; no direct access to private tables.
create or replace function aa_private.aa_parent_history(p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare f uuid;
begin
 f:=aa_private.aa_parent_family_scoped(false);
 if p_offset is null or p_offset<0 then raise exception 'Invalid offset' using errcode='22023';end if;
 return coalesce((select jsonb_agg(to_jsonb(t) order by t.created_at desc,t.id desc)
 from (select s.id,s.profile_id,s.kind,s.amount,s.created_at,r.reward_title as title
 from aa_private.aa_star_transactions s join aa_private.aa_profiles p on p.id=s.profile_id
 left join aa_private.aa_reward_requests r on r.id=s.request_id
 where p.family_id=f order by s.created_at desc,s.id desc limit 50 offset p_offset) t),'[]'::jsonb);
end $$;
create or replace function public.aa_parent_history(p_offset integer default 0)
returns jsonb language sql stable security invoker set search_path='' as $$
 select aa_private.aa_parent_history(p_offset)
$$;
revoke all on function aa_private.aa_shop_request(uuid,uuid,integer,text),public.aa_shop_request(uuid,uuid,integer,text),aa_private.aa_parent_history(integer),public.aa_parent_history(integer) from public,anon,authenticated;
grant execute on function aa_private.aa_shop_request(uuid,uuid,integer,text),public.aa_shop_request(uuid,uuid,integer,text),aa_private.aa_parent_history(integer),public.aa_parent_history(integer) to authenticated;
