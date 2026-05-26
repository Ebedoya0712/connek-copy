-- Migration: Greg workflow copy overrides (per-business custom strings)
--
-- Lets each business override the user-facing strings that Greg's
-- prompts hardcode today (button labels, intent question, intent
-- chip labels). Greg consults this map when emitting a chat_action;
-- if a key is absent, it falls back to the default in prompts.py.
--
-- Schema (JSONB, default empty object). Only documented keys below
-- are honored by build_messages — anything else is ignored, so the
-- business can stash future-keys without breaking the prompt:
--
--   {
--     "booking":    { "confirm_button": "string" },
--     "purchase":   { "confirm_button": "string" },
--     "invoice":    { "confirm_button": "string" },
--     "qualifying": {
--       "intent_question": "string",
--       "intent_labels": {
--         "booking":  "string",
--         "purchase": "string",
--         "invoice":  "string",
--         "info":     "string"
--       }
--     }
--   }
--
-- Defaults reflect the literal strings in prompts.py BOOKING_WORKFLOW /
-- PURCHASE_WORKFLOW / INVOICE_WORKFLOW / QUALIFYING_WORKFLOW. Empty map
-- = no overrides = previous behavior. Non-breaking.

ALTER TABLE public.greg
    ADD COLUMN IF NOT EXISTS workflow_copy JSONB NOT NULL DEFAULT '{}'::jsonb;

COMMENT ON COLUMN public.greg.workflow_copy IS
  'Per-business overrides for the user-facing strings hardcoded in Greg''s workflow prompts (confirm button labels, qualifying intent question + chip labels). Schema documented in migration 20260510_greg_workflow_copy.sql. Unknown keys are silently ignored.';
