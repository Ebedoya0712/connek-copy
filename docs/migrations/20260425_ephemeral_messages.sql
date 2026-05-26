-- ============================================================================
-- Ephemeral (disappearing) messages — feature: 3-dot menu → "Mensajes temporales"
--
-- Adds a per-conversation TTL. NULL means the timer is off; otherwise messages
-- whose `created_at` is older than now() - ephemeral_seconds are treated as
-- expired by the client (filtered out at render time). A future server-side
-- sweep can hard-delete those rows; for now the row stays in the DB until then.
--
-- Idempotent: safe to re-run.
-- ============================================================================

alter table public.conversations
  add column if not exists ephemeral_seconds integer;

comment on column public.conversations.ephemeral_seconds is
  'When non-null, messages older than now() - ephemeral_seconds are treated as expired by clients (WhatsApp-style disappearing messages). NULL = off.';
