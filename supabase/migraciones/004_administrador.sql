-- =============================================================================
-- 004_administrador.sql
-- Papel de ADMINISTRADOR para poder dar de alta entrenadores y registrar
-- pagos desde la web (antes solo se podía desde el panel de Supabase).
--
-- ¿Quién es administrador? El usuario cuya cuenta lleva "rol": "admin" en
-- app_metadata. Ese dato va dentro del token de sesión (JWT) y SOLO se puede
-- cambiar desde el panel de Supabase, así que nadie puede hacerse
-- administrador a sí mismo desde la web.
--
-- Para nombrar a alguien administrador (una vez, en el SQL Editor del panel):
--   update auth.users
--   set raw_app_meta_data = raw_app_meta_data || '{"rol":"admin"}'
--   where email = 'correo@ejemplo.com';
-- Después esa persona tiene que cerrar sesión y volver a entrar.
--
-- Solo se AÑADEN políticas: no se cambia ninguna tabla ni columna.
-- =============================================================================

create policy "entrenador: admin da de alta"
on public.entrenador for insert
to authenticated
with check ((select auth.jwt() -> 'app_metadata' ->> 'rol') = 'admin');

create policy "pago: admin registra pagos"
on public.pago for insert
to authenticated
with check ((select auth.jwt() -> 'app_metadata' ->> 'rol') = 'admin');

create policy "pago: admin ve todos"
on public.pago for select
to authenticated
using ((select auth.jwt() -> 'app_metadata' ->> 'rol') = 'admin');

create policy "cliente: admin ve todos"
on public.cliente for select
to authenticated
using ((select auth.jwt() -> 'app_metadata' ->> 'rol') = 'admin');
