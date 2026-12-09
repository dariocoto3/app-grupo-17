-- =============================================================================
-- 005_politicas_admin_formato.sql
-- Reescribe las 4 políticas del administrador (migración 004) con la forma
-- exacta que recomienda Supabase: ((select auth.jwt()) -> ...).
--
-- ¿Por qué? El revisor de Supabase ("Auth RLS Initialization Plan") avisaba
-- de que estas políticas podían calcular auth.jwt() una vez POR CADA FILA.
-- En realidad no pasaba: PostgreSQL ya lo calculaba una sola vez (lo hemos
-- comprobado con EXPLAIN, que muestra "InitPlan" y "One-Time Filter"). Pero
-- el revisor busca el texto exacto "(select auth.jwt())" y en la 004 estaba
-- escrito como "(select auth.jwt() -> 'app_metadata' ->> 'rol')".
--
-- Lo que hace cada política NO cambia: solo cambia dónde va el paréntesis.
-- No se toca ninguna tabla ni columna.
--
-- "alter policy" cambia una política que ya existe sin borrarla, así que en
-- ningún momento la tabla se queda sin protección.
-- =============================================================================

alter policy "entrenador: admin da de alta"
on public.entrenador
with check (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');

alter policy "pago: admin registra pagos"
on public.pago
with check (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');

alter policy "pago: admin ve todos"
on public.pago
using (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');

alter policy "cliente: admin ve todos"
on public.cliente
using (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');
