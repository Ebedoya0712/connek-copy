-- Migration: per-workflow toggles for Greg
--
-- The business owner can disable individual workflows from their Greg panel
-- (Selects automáticos tab in Flutter / connek-admin web). When a workflow
-- is OFF, build_messages does not inject it into the system prompt at all,
-- so the LLM has no instructions to run that flow even if the client asks
-- for it. Greg falls back to plain text and (for booking/invoice/qualifying)
-- can suggest contacting the business directly.
--
-- Decision: PURCHASES is intentionally NOT a toggle here. Purchase ends in
-- payment.charge — we don't expose that flow as configurable until it has
-- gone through more battle-testing. If a business wants no purchases,
-- service_by_business returning an empty list naturally gates Greg out.
--
-- Defaults reflect the previous behavior (every workflow was implicitly
-- always on), so this migration is non-breaking for existing businesses.

ALTER TABLE public.greg
    ADD COLUMN IF NOT EXISTS enable_bookings_flow BOOLEAN NOT NULL DEFAULT TRUE;

ALTER TABLE public.greg
    ADD COLUMN IF NOT EXISTS enable_invoices_flow BOOLEAN NOT NULL DEFAULT TRUE;

ALTER TABLE public.greg
    ADD COLUMN IF NOT EXISTS enable_qualifying_flow BOOLEAN NOT NULL DEFAULT TRUE;

COMMENT ON COLUMN public.greg.enable_bookings_flow IS
  'When FALSE, build_messages omits BOOKING_WORKFLOW from the system prompt and Greg cannot drive bookings. The booking_create tool stays in the allowlist (other agents may use it) but the LLM has no scaffolding to use it.';

COMMENT ON COLUMN public.greg.enable_invoices_flow IS
  'When FALSE, build_messages omits INVOICE_WORKFLOW from the system prompt. quote_from_booking/quote_pdf stay whitelisted but Greg has no instructions on when to call them.';

COMMENT ON COLUMN public.greg.enable_qualifying_flow IS
  'When FALSE, build_messages omits QUALIFYING_WORKFLOW. New cold leads get a plain text greeting and Greg waits for the client to state intent explicitly instead of running multi-selection chips up front.';
