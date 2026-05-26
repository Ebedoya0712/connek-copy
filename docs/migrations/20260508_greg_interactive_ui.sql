-- Migration: Greg interactive UI configuration
--
-- Lets each business tune how aggressively Greg uses chat_action UI
-- (chips, date pickers, profile cards) vs plain-text replies. Greg
-- already supports all those widgets via tools/context_tools.py:send_chat_action;
-- what was missing is a per-business switch read by the agent before each turn,
-- so the prompt can be biased without code changes.
--
-- Columns:
--   * interactive_ui_mode — 'aggressive' | 'balanced' | 'text_only'
--       aggressive: prefer chat_action whenever the next answer is a finite
--                   pick; only use plain text for greetings and free-form data
--                   (name, email, etc.). This matches the screenshots Petter sent.
--       balanced  : default. Use chat_action for the obvious cases (booking
--                   slots, service picks, agent profiles) but fall back to
--                   text otherwise.
--       text_only : never offer UI; legacy mode for low-effort businesses or
--                   integrations that can't render UI (raw WhatsApp text).
--
--   * default_quick_replies — JSONB array of pre-built single-selection
--       chip sets the business pre-defines. Schema:
--           [
--             { "trigger": "lead_qualifying",
--               "title":   "¿Qué tipo de comprador eres?",
--               "options": [
--                 { "label": "Nuevo comprador",  "value": "new" },
--                 { "label": "Inversionista",    "value": "investor" }
--               ] },
--             ...
--           ]
--       Greg consults this list when building a chat_action for which a
--       trigger key matches; if no match, it generates options dynamically.
--
--   * agent_handoff_cards — JSONB array of profile-card definitions for
--       human handoff (the "AGENTE INMOBILIARIO" cards in screenshot 5).
--       When Greg decides to escalate it pulls the matching cards from here
--       instead of inventing them. Schema mirrors the profile-cards payload:
--           [
--             { "image":"...", "title":"Gonzalo Núñez",
--               "subtitle":"Real Estate Broker", "organization":"THE AGENCY",
--               "location":"Montréal",
--               "badges":[{"label":"Compra y venta · Montréal"}],
--               "primary_button":{"label":"Ver perfil","value":"agent:gonzalo:view"},
--               "secondary_button":{"label":"Agendar","value":"agent:gonzalo:book"} },
--             ...
--           ]

ALTER TABLE public.greg
    ADD COLUMN IF NOT EXISTS interactive_ui_mode TEXT NOT NULL DEFAULT 'balanced'
        CHECK (interactive_ui_mode IN ('aggressive', 'balanced', 'text_only'));

ALTER TABLE public.greg
    ADD COLUMN IF NOT EXISTS default_quick_replies JSONB NOT NULL DEFAULT '[]';

ALTER TABLE public.greg
    ADD COLUMN IF NOT EXISTS agent_handoff_cards JSONB NOT NULL DEFAULT '[]';

COMMENT ON COLUMN public.greg.interactive_ui_mode IS
  'Per-business switch read by connek-agents before each turn. ''aggressive'' = use chat_action for any finite pick; ''balanced'' = current behavior; ''text_only'' = never use UI widgets.';

COMMENT ON COLUMN public.greg.default_quick_replies IS
  'Pre-built single-selection chip sets keyed by a trigger string. Greg uses these instead of inventing options when the trigger matches the current step. Schema: [{trigger, title, options:[{label,value}]}]';

COMMENT ON COLUMN public.greg.agent_handoff_cards IS
  'Profile-card definitions Greg uses when escalating to a human agent. Schema mirrors send_chat_action profile-cards payload.';
