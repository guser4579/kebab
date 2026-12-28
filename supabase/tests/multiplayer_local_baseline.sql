-- Disposable fixture for the repository's missing pre-migration schema.
-- Use exclusively in a fresh local database after GoTrue initializes auth.
begin;
do $$
begin
  if current_setting('kebab.multiplayer_fixture_target', true) is distinct from 'disposable'
     or inet_server_addr() is distinct from '127.0.0.1'::inet then
    raise exception 'Run this baseline only on the disposable loopback database';
  end if;
end;
$$;

create schema storage;
create table storage.buckets(
  id text primary key, name text not null, public boolean not null default false,
  file_size_limit bigint, allowed_mime_types text[]
);
create table storage.objects(
  id uuid primary key default gen_random_uuid(), name text not null,
  bucket_id text references storage.buckets(id), owner_id text, metadata jsonb,
  unique(bucket_id, name)
);
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated, anon;
grant select, insert, delete on storage.objects to authenticated;

create table public.entries(
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id),
  parent_id uuid references public.entries(id) on delete cascade,
  root_id uuid references public.entries(id) on delete cascade,
  depth integer not null default 0,
  content text not null, created_at timestamptz not null default now(),
  pinned_at timestamptz, is_content_hidden boolean not null default false,
  resurface_count integer not null default 0, fire_count integer not null default 0,
  last_resurfaced_at timestamptz, attachments jsonb
);
create function public.fixture_set_root() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.parent_id is null then new.root_id := new.id; end if;
  return new;
end;
$$;
create trigger fixture_entry_root before insert on public.entries
  for each row execute function public.fixture_set_root();
alter table public.entries enable row level security;
create policy "Users can view their own entries" on public.entries for select to authenticated using (user_id = auth.uid());
create policy "Users can insert their own entries" on public.entries for insert to authenticated with check (user_id = auth.uid());
create policy "Users can update their own entries" on public.entries for update to authenticated using (user_id = auth.uid());
create policy "Users can delete their own entries" on public.entries for delete to authenticated using (user_id = auth.uid());
grant select, insert, update, delete on public.entries to authenticated;

create table public.collections(
  id uuid primary key default gen_random_uuid(), name text not null,
  created_by uuid not null references auth.users(id), parent_id uuid references public.collections(id)
);
create table public.collection_entries(
  entry_id uuid not null references public.entries(id) on delete cascade,
  collection_id uuid not null references public.collections(id) on delete cascade,
  primary key(entry_id, collection_id)
);
create table public.collection_members(
  collection_id uuid not null references public.collections(id),
  user_id uuid not null references auth.users(id), primary key(collection_id, user_id)
);
alter table public.collections enable row level security;
alter table public.collection_entries enable row level security;
alter table public.collection_members enable row level security;
create policy collections_select_member on public.collections for select to authenticated using (created_by = auth.uid());
create policy collection_members_select_self on public.collection_members for select to authenticated using (user_id = auth.uid());
create policy collection_entries_select_member on public.collection_entries for select to authenticated using (false);
grant select on public.collections, public.collection_entries, public.collection_members to authenticated;
create function public.get_my_collections() returns setof public.collections
  language sql stable set search_path = '' as $$
    select * from public.collections where created_by = auth.uid()
  $$;

create table public.profiles(
  id uuid primary key references auth.users(id), email text,
  display_name text, avatar_url text, created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
create policy "Users can view own profile" on public.profiles for select to authenticated using (id = auth.uid());
create policy "Users can update own profile" on public.profiles for update to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
create policy "Users can insert own profile" on public.profiles for insert to authenticated with check (id = auth.uid());
grant select, insert, update on public.profiles to authenticated;
commit;

-- Legacy private resurface remains available alongside the multiplayer RPC.
create or replace function public.resurface_entry(entry_id uuid)
returns void language sql set search_path = '' as $$
  update public.entries set resurface_count = resurface_count + 1, last_resurfaced_at = now()
  where id = entry_id and user_id = auth.uid() and parent_id is null and pinned_at is null;
$$;
