-- =============================================================================
-- 009_fotos_de_perfil.sql
-- Fotos de perfil guardadas en Supabase Storage (el almacén de archivos de
-- Supabase), para que otras personas puedan verlas: el entrenador ve la de
-- sus alumnos y recepción ve la de todos.
--
-- No toca ninguna tabla nuestra. Añade:
--   1. Un "bucket" (cajón de archivos) privado llamado "fotos". Cada cuenta
--      tiene como mucho un archivo, cuyo nombre es su id de usuario
--      (auth.uid()). La web ya reduce la foto a 192×192 antes de subirla.
--   2. Una función de ayuda en el esquema privado: ¿puedo ver esta foto?
--   3. Políticas RLS sobre storage.objects (la tabla de Supabase donde se
--      apunta cada archivo):
--        - subir, cambiar o borrar: solo la propia persona, y solo su archivo;
--        - ver: la propia persona, recepción (admin) y el entrenador de una
--          clase a la que esa persona se ha apuntado.
-- =============================================================================

-- 1. EL CAJÓN ------------------------------------------------------------------
-- public = false: sin permiso no se puede abrir ninguna foto, ni con el enlace.
-- Límite de 200 KB por archivo y solo imágenes.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', false, 204800, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- 2. ¿PUEDO VER ESTA FOTO? -----------------------------------------------------
-- p_nombre es el nombre del archivo, es decir, el id de usuario del dueño.
-- "security definer": se ejecuta con permisos de administrador para poder
-- mirar reservas y clases; por eso está en el esquema privado (no se puede
-- llamar desde fuera) y solo devuelve verdadero o falso.
create or replace function privado.puedo_ver_foto(p_nombre text)
returns boolean
language sql stable security definer set search_path = ''
as $$
    select
        -- es mi propia foto
        p_nombre = (select auth.uid())::text
        -- soy recepción
        or coalesce((select auth.jwt()) -> 'app_metadata' ->> 'rol', '') = 'admin'
        -- soy el entrenador de alguna clase a la que se ha apuntado su dueño
        or exists (
            select 1
            from public.cliente c
            join public.reserva r on r.dni_cliente = c.dni_cliente
            join public.clase k   on k.codigo_clase = r.codigo_clase
            join public.entrenador e on e.dni_entrenador = k.dni_entrenador
            where c.usuario_id::text = p_nombre
              and e.usuario_id = (select auth.uid())
        );
$$;

revoke execute on function privado.puedo_ver_foto(text) from public, anon;
grant  execute on function privado.puedo_ver_foto(text) to authenticated;

-- 3. POLÍTICAS -----------------------------------------------------------------
create policy "fotos: ver si tengo permiso"
on storage.objects for select
to authenticated
using (bucket_id = 'fotos' and privado.puedo_ver_foto(name));

create policy "fotos: subir la mía"
on storage.objects for insert
to authenticated
with check (bucket_id = 'fotos' and name = (select auth.uid())::text);

create policy "fotos: cambiar la mía"
on storage.objects for update
to authenticated
using      (bucket_id = 'fotos' and name = (select auth.uid())::text)
with check (bucket_id = 'fotos' and name = (select auth.uid())::text);

create policy "fotos: borrar la mía"
on storage.objects for delete
to authenticated
using (bucket_id = 'fotos' and name = (select auth.uid())::text);
