-- =============================================================================
-- 003_funciones_privadas.sql
-- Corrige el aviso de seguridad de Supabase
-- "Signed-In Users Can Execute SECURITY DEFINER Function" (lint 0029).
--
-- Problema: todo lo que está en el esquema "public" se publica en la API.
-- Las 4 funciones de ayuda de 002 (mi_dni_cliente, mi_dni_entrenador,
-- es_alumno_mio, es_clase_mia) se podían llamar desde fuera como
-- /rest/v1/rpc/<nombre>. Como son "security definer" (se ejecutan con
-- permisos de administrador), es mejor que no estén a la vista.
--
-- Solución: moverlas a un esquema "privado", que Supabase NO publica en la
-- API. Las políticas siguen funcionando igual, porque PostgreSQL las enlaza
-- con la función en sí, no con su nombre.
-- =============================================================================

create schema if not exists privado;

-- Los usuarios con sesión necesitan "entrar" al esquema para que las
-- políticas puedan usar las funciones (las políticas se evalúan con el
-- usuario que hace la consulta).
revoke all   on schema privado from public, anon;
grant  usage on schema privado to authenticated;

-- 1. Mover las funciones.
alter function public.mi_dni_cliente()        set schema privado;
alter function public.mi_dni_entrenador()     set schema privado;
alter function public.es_alumno_mio(text)     set schema privado;
alter function public.es_clase_mia(bigint)    set schema privado;

-- 2. Dos de ellas llaman por nombre a mi_dni_entrenador(), que ya no está
--    en public: se actualiza su código (mismo comportamiento).
create or replace function privado.es_alumno_mio(p_dni_cliente text)
returns boolean
language sql stable security definer set search_path = ''
as $$
    select exists (
        select 1
        from public.reserva r
        join public.clase c on c.codigo_clase = r.codigo_clase
        where r.dni_cliente = p_dni_cliente
          and c.dni_entrenador = privado.mi_dni_entrenador()
    );
$$;

create or replace function privado.es_clase_mia(p_codigo_clase bigint)
returns boolean
language sql stable security definer set search_path = ''
as $$
    select exists (
        select 1 from public.clase
        where codigo_clase = p_codigo_clase
          and dni_entrenador = privado.mi_dni_entrenador()
    );
$$;

-- 3. El trigger proteger_reserva también las llamaba por nombre.
create or replace function public.proteger_reserva()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    if (select auth.uid()) is null then
        return new;  -- administrador desde el panel
    end if;

    if new.dni_cliente <> old.dni_cliente or new.codigo_clase <> old.codigo_clase
       or new.fecha_reserva <> old.fecha_reserva or new.hora_reserva <> old.hora_reserva then
        raise exception 'No se puede cambiar el cliente, la clase ni la fecha de una reserva';
    end if;

    if new.asistencia <> old.asistencia
       and not privado.es_clase_mia(new.codigo_clase) then
        raise exception 'Solo el entrenador de la clase puede marcar la asistencia';
    end if;

    if new.estado <> old.estado
       and new.dni_cliente is distinct from privado.mi_dni_cliente() then
        raise exception 'Solo el propio cliente puede cancelar o reactivar su reserva';
    end if;

    return new;
end;
$$;

-- 4. Permisos (se mantienen igual que antes: solo usuarios con sesión).
revoke execute on all functions in schema privado from public, anon;
grant  execute on all functions in schema privado to authenticated;
