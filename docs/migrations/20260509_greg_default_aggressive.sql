-- 20260509: subir el default de interactive_ui_mode de 'balanced' a
-- 'aggressive' para todos los businesses.
--
-- Motivo: el modo 'balanced' tiene una directriz suave ("para casos
-- obvios, chips") que el LLM interpretaba como permisiva y terminaba
-- escribiendo opciones inline ("¿asalariado, autónomo, pensionado u
-- otro?") en vez de emitir un multi-selection chat_action. La regla
-- AUTO-DETECT añadida en greg/context.py es ahora industry-agnostic
-- y queremos que se aplique con el mayor peso posible para todos los
-- businesses por defecto.
--
-- Los businesses que ELIGIERON 'text_only' explícitamente (porque su
-- canal es WhatsApp puro, SMS, o lo configuraron así a propósito) se
-- mantienen sin cambios — no queremos pisarles esa decisión.

-- 1) Bumpear los que estén en el default histórico ('balanced'):
UPDATE public.greg
SET interactive_ui_mode = 'aggressive'
WHERE interactive_ui_mode = 'balanced'
   OR interactive_ui_mode IS NULL;

-- 2) Cambiar el DEFAULT de la columna para nuevos businesses:
ALTER TABLE public.greg
    ALTER COLUMN interactive_ui_mode SET DEFAULT 'aggressive';

-- 3) Actualizar el COMMENT para reflejar el nuevo default:
COMMENT ON COLUMN public.greg.interactive_ui_mode IS
    'Modo de UI interactiva del agente. Default ''aggressive''. Valores: '
    '''aggressive'' (chips para todo lo posible) | ''balanced'' (chips '
    'sólo para casos obvios) | ''text_only'' (sin chips, plain text).';

-- Verificación: ver el reparto post-update
-- SELECT interactive_ui_mode, COUNT(*) FROM public.greg GROUP BY 1;
