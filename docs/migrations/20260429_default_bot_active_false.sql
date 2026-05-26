-- ============================================================================
-- Default `conversations.bot_active` to false + reset existing rows.
--
-- Originally the `/messages` service created conversations with
-- `bot_active = true` so Greg AI answered every new chat by default.
-- We changed the policy: Greg should be OFF until the business owner
-- explicitly flips him on from the chat input (the "Greg avatar" toggle
-- next to the "+" pill). This migration:
--
--   1. Sets the column default to FALSE so any future inserts that
--      don't specify a value land with Greg disabled.
--   2. Flips every existing conversation that's currently `true` back to
--      `false` so the change applies retroactively.
--
-- Idempotent: safe to re-run. Steps that are already in the desired
-- state are no-ops.
-- ============================================================================

alter table public.conversations
  alter column bot_active set default false;

update public.conversations
   set bot_active = false
 where bot_active is distinct from false;

comment on column public.conversations.bot_active is
  'When true, Greg AI replies on behalf of the business in this conversation. Defaults to false; the business owner toggles it from the chat UI.';
