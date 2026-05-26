-- ============================================================================
-- Group mute — server-side flag so the connek-ai push fan-out skips members
-- who silenced the group. Pairs with the local chime/banner suppression that
-- the Flutter app already does via SharedPreferences.
--
-- Idempotent: safe to re-run.
-- ============================================================================

alter table public.group_members
  add column if not exists muted boolean not null default false;

create index if not exists idx_group_members_muted
  on public.group_members (conversation_id, client_id)
  where muted = true;

comment on column public.group_members.muted is
  'When true, _send_group_message in connek-ai must skip pushing to this member. The Flutter app also suppresses the local chime/banner.';
