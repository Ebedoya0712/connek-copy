-- ============================================================================
-- Storage bucket + policies para attachments del chat
--
-- El app sube fotos/videos/documentos/audios a `storage.objects` bajo el
-- bucket `chat_files`. Este script:
--   1. Crea el bucket si no existe (público, porque el cliente usa
--      getPublicUrl() para renderizar las URLs directamente).
--   2. Agrega policies de INSERT/SELECT/DELETE para usuarios autenticados.
--
-- Idempotente — safe to re-run.
-- Corre esto en el SQL Editor del Supabase Dashboard.
-- ============================================================================

-- 1. Crear el bucket público si no existe ----------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'chat_files',
  'chat_files',
  true,
  52428800, -- 50 MB per file
  null      -- allow any MIME (image/*, video/*, application/pdf, etc.)
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit;

-- 2. Policies --------------------------------------------------------------
-- Read: cualquier usuario autenticado puede leer (el bucket es public para
-- getPublicUrl — RLS de objects solo afecta operaciones autenticadas).
drop policy if exists "chat_files_read_authenticated" on storage.objects;
create policy "chat_files_read_authenticated"
  on storage.objects
  for select
  to authenticated
  using (bucket_id = 'chat_files');

-- Insert: usuarios autenticados pueden subir bajo la carpeta uploads/.
-- El app escribe a `uploads/{conversation_id}/{timestamp}_{filename}`.
drop policy if exists "chat_files_insert_authenticated" on storage.objects;
create policy "chat_files_insert_authenticated"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'chat_files'
    and (storage.foldername(name))[1] = 'uploads'
  );

-- Update: el mismo dueño puede actualizar (útil para upsert).
drop policy if exists "chat_files_update_authenticated" on storage.objects;
create policy "chat_files_update_authenticated"
  on storage.objects
  for update
  to authenticated
  using (bucket_id = 'chat_files' and owner = auth.uid())
  with check (bucket_id = 'chat_files' and owner = auth.uid());

-- Delete: el mismo dueño puede borrar sus archivos.
drop policy if exists "chat_files_delete_authenticated" on storage.objects;
create policy "chat_files_delete_authenticated"
  on storage.objects
  for delete
  to authenticated
  using (bucket_id = 'chat_files' and owner = auth.uid());
