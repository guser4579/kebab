-- =============================================================================
-- Sanitized authoritative hosted baseline contract captured 2026-12-28
-- =============================================================================
-- This file encodes only catalog/configuration evidence required to compile the
-- multiplayer migrations. It contains no application rows, auth identities,
-- object paths, secrets, or storage object metadata.
--
-- Run only against a disposable schema-only restore made from the approved
-- production logical backup, before applying 20261228 or later. The transaction
-- is read-only and always rolls back, but the explicit opt-in remains required
-- so this cannot be mistaken for a production migration.
-- =============================================================================

begin read only;

-- set local kebab.allow_hosted_baseline_contract = 'on';
-- set local kebab.multiplayer_fixture_target = 'disposable';

do $$
declare
  v_actual text[];
  v_expected constant text[] := array[
    'id:uuid:NO:NEVER',
    'user_id:uuid:NO:NEVER',
    'parent_id:uuid:YES:NEVER',
    'root_id:uuid:YES:NEVER',
    'content:text:NO:NEVER',
    'created_at:timestamp with time zone:NO:NEVER',
    'pinned_at:timestamp with time zone:YES:NEVER',
    'is_content_hidden:boolean:NO:NEVER',
    'attachments:jsonb:YES:NEVER',
    'fts:tsvector:YES:ALWAYS',
    'resurface_count:integer:NO:NEVER',
    'last_resurfaced_at:timestamp with time zone:YES:NEVER',
    'depth:integer:NO:NEVER',
    'fire_count:integer:NO:NEVER'
  ];
begin
  if current_setting('kebab.allow_hosted_baseline_contract', true)
       is distinct from 'on'
     or current_setting('kebab.multiplayer_fixture_target', true)
       is distinct from 'disposable' then
    raise exception 'Refusing to run: enable both disposable-baseline safety switches';
  end if;

  if current_setting('server_version_num')::integer < 170000 then
    raise exception 'ASSERTION FAILED: hosted baseline requires PostgreSQL 17+';
  end if;

  if to_regclass('public.entries') is null
     or to_regclass('public.collections') is null
     or to_regclass('public.collection_entries') is null
     or to_regclass('public.collection_members') is null
     or to_regclass('public.entry_reminders') is null
     or to_regclass('public.profiles') is null then
    raise exception 'ASSERTION FAILED: required hosted legacy relation is absent';
  end if;

  select array_agg(
           concat_ws(':', column_name, data_type, is_nullable, is_generated)
           order by ordinal_position
         )
  into v_actual
  from information_schema.columns
  where table_schema = 'public' and table_name = 'entries';

  if v_actual is distinct from v_expected then
    raise exception 'ASSERTION FAILED: hosted entries contract drifted: %', v_actual;
  end if;

  if to_regprocedure(
       'public.get_feed_page(uuid,boolean,integer,timestamp with time zone,uuid)'
     ) is null
     or to_regprocedure('public.get_feed_entries()') is null
     or to_regprocedure('public.search_entries(text)') is null
     or to_regprocedure('public.search_entries_v2(text)') is null
     or to_regprocedure('public.delete_account()') is null
     or to_regprocedure('public.set_root_id()') is null then
    raise exception 'ASSERTION FAILED: required hosted legacy function signature is absent';
  end if;

  if not exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname = 'entries'
      and c.relrowsecurity
      and not c.relforcerowsecurity
  ) then
    raise exception 'ASSERTION FAILED: hosted entries RLS shape drifted';
  end if;

  if (select count(*) from pg_policies
      where schemaname = 'public'
        and tablename = 'entries'
        and policyname in (
          'Users can view their own entries',
          'Users can insert their own entries',
          'Users can update their own entries',
          'Users can delete their own entries'
        )) <> 4 then
    raise exception 'ASSERTION FAILED: hosted private-entry policies drifted';
  end if;

  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.entries'::regclass
      and conname = 'entries_parent_id_fkey'
      and pg_get_constraintdef(oid, true)
          = 'FOREIGN KEY (parent_id) REFERENCES entries(id) ON DELETE CASCADE'
  ) or not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.entries'::regclass
      and conname = 'entries_user_id_fkey'
      and pg_get_constraintdef(oid, true)
          = 'FOREIGN KEY (user_id) REFERENCES auth.users(id)'
  ) then
    raise exception 'ASSERTION FAILED: hosted entry foreign-key contract drifted';
  end if;

  if not exists (
    select 1 from pg_extension
    where extname = 'pgcrypto'
  ) then
    raise exception 'ASSERTION FAILED: hosted pgcrypto extension is absent';
  end if;

  -- Legacy entry-images/link-preview-images are intentionally recorded as
  -- public. Multiplayer sharing rejects their attachments and uses a separate
  -- private bucket; this fixture must not silently normalize that baseline.
  if not exists (
    select 1 from storage.buckets
    where id = 'entry-images' and public
      and file_size_limit = 10485760
  ) or not exists (
    select 1 from storage.buckets
    where id = 'entry-files' and not public
      and file_size_limit = 52428800
  ) or not exists (
    select 1 from storage.buckets
    where id = 'link-preview-images' and public
  ) then
    raise exception 'ASSERTION FAILED: hosted legacy storage-bucket contract drifted';
  end if;

  if (select count(*)
      from pg_publication_rel pr
      join pg_publication p on p.oid = pr.prpubid
      where p.pubname = 'supabase_realtime') <> 0 then
    raise exception 'ASSERTION FAILED: hosted Realtime publication is no longer empty';
  end if;

  if to_regclass('supabase_migrations.schema_migrations') is not null then
    raise exception 'ASSERTION FAILED: unexpected hosted migration-history table exists';
  end if;

  if exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relname like 'multiplayer_%'
  ) then
    raise exception 'ASSERTION FAILED: baseline already contains multiplayer relations';
  end if;
end;
$$;

rollback;
