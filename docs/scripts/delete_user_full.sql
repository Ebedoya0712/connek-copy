-- ============================================================================
-- DELETE USER (FULL HARD-DELETE) — adrianping@gmail.com + kimjeonmin329@gmail.com
--
-- ⚠️  DESTRUCTIVO E IRREVERSIBLE.
--
-- Cómo usar:
--   1. Pega este script en el SQL Editor de Supabase (proyecto productivo).
--   2. Lo corres tal cual está → termina en ROLLBACK.  Vas a ver en los
--      RAISE NOTICE cuántas filas se BORRARÍAN, sin commitearlo.
--   3. Si los conteos te encajan, cambia la última línea de `ROLLBACK;` a
--      `COMMIT;` y vuelve a correrlo.  Esa segunda ejecución borra de verdad.
--
-- Notas técnicas:
--   - Asume el schema actual: client.user_id = auth.users.id (uuid),
--     business.owner_client_id = client.id (int), staff.staff_client_id
--     = client.id, etc.
--   - Borrar de auth.users dispara los ON DELETE CASCADE de la mayoría de
--     tablas que apuntan a un user. Aún así limpiamos a mano las tablas
--     que tienen ON DELETE SET NULL para no dejar huérfanos.
--   - Si una tabla referenciada NO existe en tu Supabase, la sentencia
--     correspondiente puede fallar — el `BEGIN ... ROLLBACK` te garantiza
--     que en ese caso no se borra nada.  Si pasa, comenta esa tabla y
--     vuelve a correr el ensayo.
-- ============================================================================

BEGIN;

-- ── Resolver IDs de los dos usuarios ────────────────────────────────────────
DO $$
DECLARE
    target_emails TEXT[] := ARRAY[
        'adrianping@gmail.com',
        'kimjeonmin329@gmail.com'
    ];
    user_uuids UUID[];
    client_ids INT[];
    business_ids INT[];
    staff_ids INT[];
    deleted_count INT;
BEGIN
    -- 1) Buscar UUIDs en auth.users
    SELECT array_agg(id) INTO user_uuids
    FROM auth.users
    WHERE lower(email) = ANY(SELECT lower(unnest(target_emails)));

    IF user_uuids IS NULL OR array_length(user_uuids, 1) = 0 THEN
        RAISE NOTICE 'No se encontraron usuarios en auth.users para esos correos. Aborto.';
        RETURN;
    END IF;

    RAISE NOTICE 'auth.users encontrados: % uuid(s) → %', array_length(user_uuids, 1), user_uuids;

    -- 2) Resolver client.id desde user_id
    SELECT array_agg(id) INTO client_ids
    FROM public.client
    WHERE user_id = ANY(user_uuids);

    RAISE NOTICE 'client filas asociadas: % → %',
        COALESCE(array_length(client_ids, 1), 0), client_ids;

    -- 3) Resolver business propios (donde son owners)
    IF client_ids IS NOT NULL THEN
        SELECT array_agg(id) INTO business_ids
        FROM public.business
        WHERE owner_client_id = ANY(client_ids);
        RAISE NOTICE 'businesses propios: % → %',
            COALESCE(array_length(business_ids, 1), 0), business_ids;
    END IF;

    -- 4) Resolver filas de staff (en business ajenos)
    IF client_ids IS NOT NULL THEN
        SELECT array_agg(id) INTO staff_ids
        FROM public.staff
        WHERE staff_client_id = ANY(client_ids);
        RAISE NOTICE 'staff rows (en business ajenos): % → %',
            COALESCE(array_length(staff_ids, 1), 0), staff_ids;
    END IF;

    -- ─────────────────────────────────────────────────────────────────────────
    -- A) BORRAR LO ASOCIADO A SUS BUSINESS (si tienen)
    -- ─────────────────────────────────────────────────────────────────────────
    IF business_ids IS NOT NULL AND array_length(business_ids, 1) > 0 THEN

        -- Bookings de esos business
        DELETE FROM public.bookings WHERE business_id = ANY(business_ids);
        GET DIAGNOSTICS deleted_count = ROW_COUNT;
        RAISE NOTICE '  ↳ bookings: %', deleted_count;

        -- Servicios
        DELETE FROM public.services WHERE business_id = ANY(business_ids);
        GET DIAGNOSTICS deleted_count = ROW_COUNT;
        RAISE NOTICE '  ↳ services: %', deleted_count;

        -- Staff (empleados de su negocio)
        DELETE FROM public.staff WHERE business_id = ANY(business_ids);
        GET DIAGNOSTICS deleted_count = ROW_COUNT;
        RAISE NOTICE '  ↳ staff (de su business): %', deleted_count;

        -- Plantillas de turno
        DELETE FROM public.shift_templates WHERE business_id = ANY(business_ids);
        GET DIAGNOSTICS deleted_count = ROW_COUNT;
        RAISE NOTICE '  ↳ shift_templates: %', deleted_count;

        -- Recursos del negocio
        BEGIN
            DELETE FROM public.resources WHERE business_id = ANY(business_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE '  ↳ resources: %', deleted_count;
        EXCEPTION WHEN undefined_table THEN
            RAISE NOTICE '  ↳ resources: tabla no existe, skip';
        END;

        -- Posts del negocio
        BEGIN
            DELETE FROM public.posts WHERE business_id = ANY(business_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE '  ↳ posts: %', deleted_count;
        EXCEPTION WHEN undefined_table THEN
            RAISE NOTICE '  ↳ posts: tabla no existe, skip';
        END;

        -- Reviews recibidas como negocio
        BEGIN
            DELETE FROM public.business_reviews WHERE business_id = ANY(business_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE '  ↳ business_reviews: %', deleted_count;
        EXCEPTION WHEN undefined_table THEN
            RAISE NOTICE '  ↳ business_reviews: tabla no existe, skip';
        END;

        -- Leads dirigidos al negocio
        BEGIN
            DELETE FROM public.leads WHERE business_id = ANY(business_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE '  ↳ leads: %', deleted_count;
        EXCEPTION WHEN undefined_table THEN
            RAISE NOTICE '  ↳ leads: tabla no existe, skip';
        END;

        -- Finalmente, los business
        DELETE FROM public.business WHERE id = ANY(business_ids);
        GET DIAGNOSTICS deleted_count = ROW_COUNT;
        RAISE NOTICE '  ↳ business: %', deleted_count;
    END IF;

    -- ─────────────────────────────────────────────────────────────────────────
    -- B) BORRAR FILAS DE STAFF AJENO (donde son empleados de otros)
    -- ─────────────────────────────────────────────────────────────────────────
    IF client_ids IS NOT NULL AND array_length(client_ids, 1) > 0 THEN
        DELETE FROM public.staff WHERE staff_client_id = ANY(client_ids);
        GET DIAGNOSTICS deleted_count = ROW_COUNT;
        RAISE NOTICE 'staff (en business ajenos): %', deleted_count;
    END IF;

    -- ─────────────────────────────────────────────────────────────────────────
    -- C) BORRAR DATOS PROPIOS DEL CLIENT
    -- ─────────────────────────────────────────────────────────────────────────
    IF client_ids IS NOT NULL AND array_length(client_ids, 1) > 0 THEN

        -- Bookings como cliente
        DELETE FROM public.bookings WHERE client_id = ANY(client_ids);
        GET DIAGNOSTICS deleted_count = ROW_COUNT;
        RAISE NOTICE 'bookings (como cliente): %', deleted_count;

        -- Reviews escritos por él
        BEGIN
            DELETE FROM public.business_reviews WHERE client_id = ANY(client_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'reviews escritos: %', deleted_count;
        EXCEPTION WHEN undefined_table THEN NULL;
        END;

        -- Bookmarks
        BEGIN
            DELETE FROM public.bookmarks WHERE client_id = ANY(client_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'bookmarks: %', deleted_count;
        EXCEPTION WHEN undefined_table THEN NULL;
        END;

        -- Notifications con client_id se borran abajo en el bloque D
        -- (con detección dinámica), así no duplicamos ni asumimos columna.
    END IF;

    -- ─────────────────────────────────────────────────────────────────────────
    -- D) BORRAR DATOS DIRECTAMENTE LIGADOS A auth.users.id (uuid)
    -- ─────────────────────────────────────────────────────────────────────────

    -- Chats / mensajes — el schema puede tener `sender_id` apuntando a
    -- auth.users (uuid) o a client.id (int). Probamos ambos.
    BEGIN
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'chat_messages'
              AND column_name  = 'sender_id'
              AND data_type    = 'uuid'
        ) THEN
            DELETE FROM public.chat_messages WHERE sender_id = ANY(user_uuids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'chat_messages (sender_id uuid): %', deleted_count;
        ELSIF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'chat_messages'
              AND column_name  = 'sender_client_id'
        ) AND client_ids IS NOT NULL THEN
            DELETE FROM public.chat_messages
            WHERE sender_client_id = ANY(client_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'chat_messages (sender_client_id): %', deleted_count;
        ELSIF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'chat_messages'
              AND column_name  = 'sender_id'
        ) AND client_ids IS NOT NULL THEN
            DELETE FROM public.chat_messages
            WHERE sender_id = ANY(client_ids::text[]::int[]);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'chat_messages (sender_id int): %', deleted_count;
        ELSE
            RAISE NOTICE 'chat_messages: columna no detectada, skip';
        END IF;
    EXCEPTION WHEN undefined_table THEN
        RAISE NOTICE 'chat_messages: tabla no existe, skip';
    END;

    BEGIN
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'chat_participants'
              AND column_name  = 'user_id'
        ) THEN
            DELETE FROM public.chat_participants WHERE user_id = ANY(user_uuids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'chat_participants (user_id): %', deleted_count;
        ELSIF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'chat_participants'
              AND column_name  = 'client_id'
        ) AND client_ids IS NOT NULL THEN
            DELETE FROM public.chat_participants
            WHERE client_id = ANY(client_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'chat_participants (client_id): %', deleted_count;
        ELSE
            RAISE NOTICE 'chat_participants: columna no detectada, skip';
        END IF;
    EXCEPTION WHEN undefined_table THEN
        RAISE NOTICE 'chat_participants: tabla no existe, skip';
    END;

    -- Push tokens — la tabla puede usar `client_id` (esquema actual) o
    -- `user_id` (esquemas viejos). Detectamos qué columna existe y solo
    -- intentamos con la que esté presente, evitando 42703.
    BEGIN
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'push_tokens'
              AND column_name  = 'client_id'
        ) AND client_ids IS NOT NULL THEN
            DELETE FROM public.push_tokens
            WHERE client_id = ANY(client_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'push_tokens (por client_id): %', deleted_count;
        ELSIF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'push_tokens'
              AND column_name  = 'user_id'
        ) THEN
            DELETE FROM public.push_tokens WHERE user_id = ANY(user_uuids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'push_tokens (por user_id): %', deleted_count;
        ELSE
            RAISE NOTICE 'push_tokens: tabla sin columna user_id ni client_id, skip';
        END IF;
    EXCEPTION WHEN undefined_table THEN
        RAISE NOTICE 'push_tokens: tabla no existe, skip';
    END;

    -- Sesiones (la migración nueva 20260507_user_sessions)
    BEGIN
        DELETE FROM public.user_sessions WHERE user_id = ANY(user_uuids);
        GET DIAGNOSTICS deleted_count = ROW_COUNT;
        RAISE NOTICE 'user_sessions: %', deleted_count;
    EXCEPTION WHEN undefined_table THEN NULL; END;

    -- Tickets de soporte (suyos). support_tickets.user_id apunta a
    -- auth.users.id (uuid). support_ticket_messages.sender_id idem.
    BEGIN
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'support_ticket_messages'
              AND column_name  = 'sender_id'
        ) THEN
            DELETE FROM public.support_ticket_messages
                WHERE sender_id = ANY(user_uuids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'support_ticket_messages: %', deleted_count;
        END IF;
    EXCEPTION WHEN undefined_table THEN
        RAISE NOTICE 'support_ticket_messages: tabla no existe, skip';
    END;

    BEGIN
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'support_tickets'
              AND column_name  = 'user_id'
        ) THEN
            DELETE FROM public.support_tickets WHERE user_id = ANY(user_uuids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'support_tickets: %', deleted_count;
        END IF;
    EXCEPTION WHEN undefined_table THEN
        RAISE NOTICE 'support_tickets: tabla no existe, skip';
    END;

    -- Notifications: puede usar user_id (uuid) o client_id (int).
    BEGIN
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'notifications'
              AND column_name  = 'user_id'
        ) THEN
            DELETE FROM public.notifications WHERE user_id = ANY(user_uuids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'notifications (user_id): %', deleted_count;
        END IF;
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public'
              AND table_name   = 'notifications'
              AND column_name  = 'client_id'
        ) AND client_ids IS NOT NULL THEN
            DELETE FROM public.notifications WHERE client_id = ANY(client_ids);
            GET DIAGNOSTICS deleted_count = ROW_COUNT;
            RAISE NOTICE 'notifications (client_id): %', deleted_count;
        END IF;
    EXCEPTION WHEN undefined_table THEN
        RAISE NOTICE 'notifications: tabla no existe, skip';
    END;

    -- ─────────────────────────────────────────────────────────────────────────
    -- E) BORRAR client y FINALMENTE auth.users
    -- ─────────────────────────────────────────────────────────────────────────
    IF client_ids IS NOT NULL THEN
        DELETE FROM public.client WHERE id = ANY(client_ids);
        GET DIAGNOSTICS deleted_count = ROW_COUNT;
        RAISE NOTICE 'client: %', deleted_count;
    END IF;

    -- auth.users — esto cascadea muchas FKs internas de Supabase
    DELETE FROM auth.users WHERE id = ANY(user_uuids);
    GET DIAGNOSTICS deleted_count = ROW_COUNT;
    RAISE NOTICE 'auth.users: %', deleted_count;

    RAISE NOTICE '── Borrado simulado completo. Cambia ROLLBACK por COMMIT al final del script para ejecutarlo de verdad. ──';
END $$;

-- ⚠️ Por defecto NO commitea. Cambia esta línea a `COMMIT;` cuando los
-- conteos del NOTICE te convenzan de que quieres ejecutarlo en serio.
ROLLBACK;
