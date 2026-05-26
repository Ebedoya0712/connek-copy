-- ============================================================================
-- Scheduled messages (reminders) — feature: FAB → "Recordatorio"
--
-- Flow:
--   1. Client inserts a row into `scheduled_messages` with run_at in the future.
--   2. pg_cron runs `process_due_scheduled_messages()` every minute.
--   3. Function moves due rows into `messages` (firing the existing
--      trg_enqueue_message trigger → fanout + realtime "for free")
--      and marks the source row with sent_at.
--
-- Idempotent: safe to re-run.
-- ============================================================================

create extension if not exists pg_cron;

-- 1. Table ---------------------------------------------------------------------
create table if not exists public.scheduled_messages (
  id               bigserial primary key,
  conversation_id  bigint not null references public.conversations(id) on delete cascade,
  sender           bigint not null references public.client(id) on delete cascade,
  receiver         bigint not null references public.client(id) on delete cascade,
  sender_client    boolean not null default true,
  content          text not null,
  content_type     text not null default 'text',
  run_at           timestamptz not null,
  sent_at          timestamptz,
  cancelled_at     timestamptz,
  created_at       timestamptz not null default now()
);

create index if not exists idx_scheduled_messages_pending
  on public.scheduled_messages (run_at)
  where sent_at is null and cancelled_at is null;

create index if not exists idx_scheduled_messages_sender
  on public.scheduled_messages (sender, created_at desc);

-- 2. RLS -----------------------------------------------------------------------
alter table public.scheduled_messages enable row level security;

-- Owner = whoever has `sender` equal to their own client.id (via user_id).
-- We resolve it through the `client` table. This mirrors how the rest of the
-- app checks ownership (see existing messages policies).

drop policy if exists "scheduled_messages_select_own" on public.scheduled_messages;
create policy "scheduled_messages_select_own"
  on public.scheduled_messages
  for select
  using (
    sender in (select id from public.client where user_id = auth.uid())
  );

drop policy if exists "scheduled_messages_insert_own" on public.scheduled_messages;
create policy "scheduled_messages_insert_own"
  on public.scheduled_messages
  for insert
  with check (
    sender in (select id from public.client where user_id = auth.uid())
  );

drop policy if exists "scheduled_messages_update_own" on public.scheduled_messages;
create policy "scheduled_messages_update_own"
  on public.scheduled_messages
  for update
  using (
    sender in (select id from public.client where user_id = auth.uid())
  )
  with check (
    sender in (select id from public.client where user_id = auth.uid())
  );

drop policy if exists "scheduled_messages_delete_own" on public.scheduled_messages;
create policy "scheduled_messages_delete_own"
  on public.scheduled_messages
  for delete
  using (
    sender in (select id from public.client where user_id = auth.uid())
  );

-- 3. Dispatcher ----------------------------------------------------------------
-- SECURITY DEFINER so pg_cron (running as postgres) can write to messages
-- regardless of RLS. It only acts on rows that were already authorized at
-- insert-time (RLS check above).

create or replace function public.process_due_scheduled_messages()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row   public.scheduled_messages%rowtype;
  v_count integer := 0;
begin
  for v_row in
    select *
    from public.scheduled_messages
    where sent_at is null
      and cancelled_at is null
      and run_at <= now()
    order by run_at asc
    for update skip locked
  loop
    begin
      -- Insert into messages. The trigger trg_enqueue_message will do the
      -- realtime fanout to the receiver.
      insert into public.messages (
        conversation_id,
        content,
        content_type,
        sender,
        receiver,
        sender_client,
        sender_bot
      ) values (
        v_row.conversation_id,
        v_row.content,
        v_row.content_type,
        v_row.sender,
        v_row.receiver,
        v_row.sender_client,
        false
      );

      update public.scheduled_messages
         set sent_at = now()
       where id = v_row.id;

      v_count := v_count + 1;
    exception when others then
      -- Don't let one bad row block the rest of the batch.
      raise warning 'process_due_scheduled_messages: row % failed: %',
        v_row.id, sqlerrm;
    end;
  end loop;

  return v_count;
end
$$;

-- 4. Cron ----------------------------------------------------------------------
-- Every minute. If the job already exists we replace its schedule.
do $$
begin
  perform cron.unschedule('process-due-scheduled-messages');
exception when others then
  null;
end
$$;

select cron.schedule(
  'process-due-scheduled-messages',
  '* * * * *',
  $$ select public.process_due_scheduled_messages(); $$
);
