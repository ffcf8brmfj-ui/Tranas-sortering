-- Only for disposable PostgreSQL CI; never run against Supabase production.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;
create schema auth;
create schema aa_private;
create schema aa_league;
create table auth.users(id uuid primary key,is_anonymous boolean not null);
create table auth.sessions(id uuid primary key,user_id uuid not null references auth.users(id),not_after timestamptz);
create function auth.jwt() returns jsonb language sql stable set search_path='' as $$select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb$$;
create function auth.uid() returns uuid language sql stable set search_path='' as $$select (auth.jwt()->>'sub')::uuid$$;
create function aa_private.aa_session_active() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from auth.sessions s where s.id=(auth.jwt()->>'session_id')::uuid and s.user_id=auth.uid() and (s.not_after is null or s.not_after>now()))
$$;
create table aa_private.aa_devices(user_id uuid primary key,profile_id uuid);
create table aa_private.aa_star_transactions(id uuid primary key default gen_random_uuid());
create table aa_league.groups(id uuid primary key default gen_random_uuid(),name text not null,invite_hash bytea not null unique,owner_id uuid,created_at timestamptz default now());
create table aa_league.members(id uuid primary key default gen_random_uuid(),group_id uuid not null references aa_league.groups(id),name text not null,avatar text not null,access_hash bytea not null unique,state jsonb default '{}',revision int default 0,created_at timestamptz default now(),unique(group_id,name));
create table aa_league.devices(uid uuid primary key,member_id uuid not null references aa_league.members(id));
create table aa_league.millionaire_catalog(id text primary key,subject text not null,tier integer not null,answer text not null,options text[] not null);
create table aa_league.points(member_id uuid not null references aa_league.members(id));
create table aa_league.weekly_attempts(member_id uuid not null references aa_league.members(id));
grant usage on schema aa_league to authenticated;
