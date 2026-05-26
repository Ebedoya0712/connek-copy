-- ============================================================================
-- Enable Postgres Realtime for `group_members` so the Flutter app refetches
-- the chat list when an admin adds (or removes) someone from a group.
--
-- Without this, the new member never sees the group until they manually
-- pull-to-refresh — the conversations.client1/client2 listeners only catch
-- direct chats and group-creator-side updates.
--
-- Idempotent: skips the ADD if the table is already part of the publication.
-- ============================================================================

do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'group_members'
  ) then
    execute 'alter publication supabase_realtime add table public.group_members';
  end if;
end
$$;
