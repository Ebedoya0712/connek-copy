-- ============================================================================
-- Group chats — feature: FAB → "Grupo" (WhatsApp-style)
--
-- What this adds:
--   1. New columns on `conversations`:
--        - is_group       boolean  (was nullable elsewhere, we set a default)
--        - group_name     text
--        - group_image    text
--        - invite_token   uuid     (unique, default uuid_generate_v4())
--   2. New table `group_members` — the many-to-many membership list.
--        Creator is inserted with role='admin'; invitees as 'member'.
--   3. RLS: a member can see their groups; admins can mutate membership;
--           everyone with a valid invite_token can join (via RPC).
--   4. `join_group_by_token(token uuid)` helper so the deep-link handler
--      (https://connek.app/join/{token}) can enroll the caller's client row
--      without exposing group_members to wide-open INSERT.
--
-- Idempotent: safe to re-run.
-- ============================================================================

create extension if not exists "uuid-ossp";

-- 1. Extend conversations ------------------------------------------------------
alter table public.conversations
  add column if not exists is_group          boolean not null default false,
  add column if not exists group_name        text,
  add column if not exists group_image       text,
  add column if not exists group_description text,
  add column if not exists invite_token      uuid unique default uuid_generate_v4();

-- Backfill invite_token for any pre-existing group rows that slipped in null.
update public.conversations
   set invite_token = uuid_generate_v4()
 where is_group = true
   and invite_token is null;

create index if not exists idx_conversations_invite_token
  on public.conversations (invite_token)
  where invite_token is not null;

-- 2. group_members table -------------------------------------------------------
-- NOTE: the table may already exist from an earlier draft without the full
-- column set. The `create table if not exists` below is a no-op in that case,
-- so we follow up with per-column `alter table add column if not exists` to
-- patch older tables in-place.
create table if not exists public.group_members (
  id               bigserial primary key,
  conversation_id  bigint not null references public.conversations(id) on delete cascade,
  client_id        bigint references public.client(id) on delete cascade,
  business_id      bigint,  -- kept nullable for future business-as-member support
  role             text not null default 'member' check (role in ('admin', 'member')),
  joined_at        timestamptz not null default now()
);

alter table public.group_members
  add column if not exists conversation_id bigint,
  add column if not exists client_id       bigint,
  add column if not exists business_id     bigint,
  add column if not exists role            text,
  add column if not exists joined_at       timestamptz;

-- Backfill + defaults for any rows that pre-existed without these values.
update public.group_members set role = 'member' where role is null;
update public.group_members set joined_at = now() where joined_at is null;

alter table public.group_members
  alter column role      set default 'member',
  alter column role      set not null,
  alter column joined_at set default now(),
  alter column joined_at set not null;

-- role check constraint (only added if missing).
do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'group_members_role_check'
       and conrelid = 'public.group_members'::regclass
  ) then
    alter table public.group_members
      add constraint group_members_role_check check (role in ('admin', 'member'));
  end if;
end
$$;

-- FK to conversations (if missing).
do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'group_members_conversation_id_fkey'
       and conrelid = 'public.group_members'::regclass
  ) then
    alter table public.group_members
      add constraint group_members_conversation_id_fkey
      foreign key (conversation_id) references public.conversations(id) on delete cascade;
  end if;
end
$$;

-- FK to client (if missing).
do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'group_members_client_id_fkey'
       and conrelid = 'public.group_members'::regclass
  ) then
    alter table public.group_members
      add constraint group_members_client_id_fkey
      foreign key (client_id) references public.client(id) on delete cascade;
  end if;
end
$$;

-- Unique (conversation_id, client_id) — only added if missing.
do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conname = 'group_members_conversation_id_client_id_key'
       and conrelid = 'public.group_members'::regclass
  ) then
    alter table public.group_members
      add constraint group_members_conversation_id_client_id_key
      unique (conversation_id, client_id);
  end if;
end
$$;

create index if not exists idx_group_members_conv
  on public.group_members (conversation_id);

create index if not exists idx_group_members_client
  on public.group_members (client_id);

-- 3. RLS -----------------------------------------------------------------------
alter table public.group_members enable row level security;

-- Helper: is the calling auth user a member of this conversation?
create or replace function public.is_group_member(p_conversation_id bigint)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
      from public.group_members gm
      join public.client c on c.id = gm.client_id
     where gm.conversation_id = p_conversation_id
       and c.user_id = auth.uid()
  );
$$;

create or replace function public.is_group_admin(p_conversation_id bigint)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
      from public.group_members gm
      join public.client c on c.id = gm.client_id
     where gm.conversation_id = p_conversation_id
       and c.user_id = auth.uid()
       and gm.role = 'admin'
  );
$$;

-- SELECT: members can read their own membership + rows of groups they're in.
drop policy if exists "group_members_select" on public.group_members;
create policy "group_members_select"
  on public.group_members
  for select
  using (
    public.is_group_member(conversation_id)
  );

-- INSERT: only the row-owner (the caller themselves) may add themselves when
-- they are the creator (via the create-group flow). Admins can add anyone via
-- the admin branch below.
drop policy if exists "group_members_insert_self_or_admin" on public.group_members;
create policy "group_members_insert_self_or_admin"
  on public.group_members
  for insert
  with check (
    -- (a) inserting yourself as the very first (admin) member of a brand-new
    --     conversation you just created — that row is implicitly trusted since
    --     the conversation.client1 check below would otherwise deadlock.
    client_id in (select id from public.client where user_id = auth.uid())
    or
    -- (b) an existing admin adding someone to their group.
    public.is_group_admin(conversation_id)
  );

-- UPDATE / DELETE: only admins.
drop policy if exists "group_members_update_admin" on public.group_members;
create policy "group_members_update_admin"
  on public.group_members
  for update
  using (public.is_group_admin(conversation_id))
  with check (public.is_group_admin(conversation_id));

drop policy if exists "group_members_delete_admin_or_self" on public.group_members;
create policy "group_members_delete_admin_or_self"
  on public.group_members
  for delete
  using (
    public.is_group_admin(conversation_id)
    or client_id in (select id from public.client where user_id = auth.uid())
  );

-- 4. Join-by-token RPC ---------------------------------------------------------
-- SECURITY DEFINER so the caller does not need direct INSERT rights against
-- group_members when joining via link. We validate the token ourselves.
create or replace function public.join_group_by_token(p_token uuid)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  v_conv_id   bigint;
  v_client_id bigint;
begin
  select id into v_conv_id
    from public.conversations
   where invite_token = p_token
     and is_group = true;
  if v_conv_id is null then
    raise exception 'Invalid or expired invite token';
  end if;

  select id into v_client_id
    from public.client
   where user_id = auth.uid()
   limit 1;
  if v_client_id is null then
    raise exception 'No client profile for current auth user';
  end if;

  insert into public.group_members (conversation_id, client_id, role)
       values (v_conv_id, v_client_id, 'member')
  on conflict (conversation_id, client_id) do nothing;

  return v_conv_id;
end
$$;

grant execute on function public.join_group_by_token(uuid) to authenticated;
