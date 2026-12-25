-- Only disposable CI, after existing duel CI scaffold (never production).
create table aa_private.aa_families(id uuid primary key default gen_random_uuid(),owner_id uuid not null references auth.users(id),test_mode boolean not null default false,unique(owner_id,test_mode));
create table aa_private.aa_profiles(id uuid primary key default gen_random_uuid(),family_id uuid not null references aa_private.aa_families(id),local_key text not null,grade smallint not null,label text not null,unique(family_id,local_key));
alter table aa_private.aa_devices add column revoked_at timestamptz;
alter table aa_private.aa_devices add foreign key(profile_id) references aa_private.aa_profiles(id);
grant usage on schema aa_private to authenticated;
