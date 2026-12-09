-- =============================================================================
-- 008_recepcion_altas_y_bajas.sql
--
-- Para la pestaña Recepción:
--   1. Dar de BAJA a clientes y entrenadores (y volver a darlos de alta).
--   2. Recepción puede dar de ALTA clientes y MODIFICAR sus datos y los de
--      los entrenadores.
--   3. Un cliente dado de alta por recepción enlaza su ficha al crear su
--      cuenta con el mismo email (igual que ya pasa con los entrenadores).
--
-- ¿Por qué "baja" y no "borrar"? Porque borrar una fila haría desaparecer su
-- historia: los pagos de un cliente (no se pueden perder: son dinero) o las
-- clases que dio un entrenador. Por eso la baja es una FECHA: si
-- fecha_baja está vacía, la persona está activa; si tiene fecha, está de baja
-- desde ese día. Se puede deshacer vaciándola.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. COLUMNAS NUEVAS: fecha_baja (vacía = activo).
-- -----------------------------------------------------------------------------
alter table public.cliente    add column fecha_baja date;
alter table public.entrenador add column fecha_baja date;

comment on column public.cliente.fecha_baja    is 'Vacía = cliente activo. Con fecha = de baja desde ese día.';
comment on column public.entrenador.fecha_baja is 'Vacía = entrenador activo. Con fecha = de baja desde ese día.';


-- -----------------------------------------------------------------------------
-- 2. PERMISOS NUEVOS DE RECEPCIÓN (políticas RLS).
--    No hay política de borrar (delete): nadie borra clientes ni entrenadores.
-- -----------------------------------------------------------------------------
create policy "cliente: admin da de alta"
on public.cliente for insert
to authenticated
with check (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');

create policy "cliente: admin modifica"
on public.cliente for update
to authenticated
using      (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin')
with check (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');

create policy "entrenador: admin modifica"
on public.entrenador for update
to authenticated
using      (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin')
with check (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');


-- -----------------------------------------------------------------------------
-- 3. SOLO RECEPCIÓN CAMBIA LA BAJA.
--    Un cliente puede modificar su ficha (política de la migración 002), pero
--    no debe poder quitarse la baja a sí mismo. Lo mismo un entrenador.
-- -----------------------------------------------------------------------------
create function public.proteger_baja()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    if new.fecha_baja is distinct from old.fecha_baja
       and (select auth.uid()) is not null      -- desde el panel de Supabase, sí
       and coalesce((select auth.jwt()) -> 'app_metadata' ->> 'rol', '') <> 'admin' then
        raise exception 'Solo recepción puede dar de alta o de baja.';
    end if;
    return new;
end;
$$;

revoke execute on function public.proteger_baja() from public, anon, authenticated;

create trigger cliente_proteger_baja
before update of fecha_baja on public.cliente
for each row execute function public.proteger_baja();

create trigger entrenador_proteger_baja
before update of fecha_baja on public.entrenador
for each row execute function public.proteger_baja();


-- -----------------------------------------------------------------------------
-- 4. AL DAR DE BAJA, SE CANCELA LO QUE QUEDA PENDIENTE.
--    - Cliente: sus reservas en clases que aún no han empezado.
--    - Entrenador: sus clases que aún no han empezado (así sus alumnos lo
--      ven en la app y esas reservas dejan de contar en su cupo).
--    security definer: recepción no tiene permiso para tocar reservas ni
--    clases directamente; esta función lo hace por ella solo en este caso.
-- -----------------------------------------------------------------------------
create function public.cancelar_pendientes_al_dar_de_baja()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_ahora timestamp := now() at time zone 'Europe/Madrid';
begin
    if old.fecha_baja is not null or new.fecha_baja is null then
        return new;   -- solo al pasar de activo a baja
    end if;

    if tg_table_name = 'cliente' then
        update public.reserva r
        set estado = 'cancelada'
        from public.clase c
        where c.codigo_clase = r.codigo_clase
          and r.dni_cliente = new.dni_cliente
          and r.estado = 'confirmada'
          and c.fecha + c.hora_inicio > v_ahora;
    else
        update public.clase
        set estado = 'cancelada'
        where dni_entrenador = new.dni_entrenador
          and estado = 'programada'
          and fecha + hora_inicio > v_ahora;
    end if;

    return new;
end;
$$;

revoke execute on function public.cancelar_pendientes_al_dar_de_baja() from public, anon, authenticated;

-- El trigger proteger_reserva (migración 003) solo deja cambiar el estado de
-- una reserva al propio cliente. Se añade una excepción: recepción puede
-- CANCELARLA (nunca reactivarla). Recepción no tiene ninguna política para
-- modificar reservas, así que en la práctica solo ocurre al dar de baja.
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
       and new.dni_cliente is distinct from privado.mi_dni_cliente()
       and not (new.estado = 'cancelada'
                and coalesce((select auth.jwt()) -> 'app_metadata' ->> 'rol', '') = 'admin') then
        raise exception 'Solo el propio cliente puede cancelar o reactivar su reserva';
    end if;

    return new;
end;
$$;

create trigger cliente_baja_cancela
after update of fecha_baja on public.cliente
for each row execute function public.cancelar_pendientes_al_dar_de_baja();

create trigger entrenador_baja_cancela
after update of fecha_baja on public.entrenador
for each row execute function public.cancelar_pendientes_al_dar_de_baja();


-- -----------------------------------------------------------------------------
-- 5. QUIEN ESTÁ DE BAJA NO PUEDE RESERVAR, PAGAR NI PROGRAMAR CLASES.
--    (Sí puede entrar en la app y ver su historial.)
--    Los triggers de una tabla se ejecutan por orden alfabético de nombre:
--    "..._activo_comprobar" va antes que "..._comprobar", así el mensaje que
--    sale es "está de baja" y no otro.
-- -----------------------------------------------------------------------------
create function public.comprobar_activo()
returns trigger
language plpgsql
security definer          -- necesita leer la ficha aunque no sea la suya
set search_path = ''
as $$
begin
    if tg_table_name = 'clase' then
        if exists (select 1 from public.entrenador
                   where dni_entrenador = new.dni_entrenador and fecha_baja is not null) then
            raise exception 'Este entrenador está de baja: no puede programar clases.';
        end if;
    else  -- reserva o pago
        if tg_table_name = 'reserva' then
            if new.estado <> 'confirmada' then
                return new;   -- cancelar una reserva siempre se puede
            end if;
        end if;
        if exists (select 1 from public.cliente
                   where dni_cliente = new.dni_cliente and fecha_baja is not null) then
            raise exception 'Este cliente está de baja. Para volver, pide el alta en recepción.';
        end if;
    end if;
    return new;
end;
$$;

revoke execute on function public.comprobar_activo() from public, anon, authenticated;

create trigger reserva_activo_comprobar
before insert or update of estado on public.reserva
for each row execute function public.comprobar_activo();

create trigger pago_activo_comprobar
before insert on public.pago
for each row execute function public.comprobar_activo();

create trigger clase_activo_comprobar
before insert on public.clase
for each row execute function public.comprobar_activo();


-- -----------------------------------------------------------------------------
-- 6. ENLAZAR LA FICHA DEL CLIENTE CON SU CUENTA.
--    Igual que enlazar_mi_ficha_de_entrenador (migración 006): si recepción
--    dio de alta al cliente con su email, al crear su cuenta con ese email y
--    CONFIRMARLO, su ficha queda enlazada. Devuelve el DNI, o null.
--    Está en "public" a propósito, para que la web pueda llamarla.
-- -----------------------------------------------------------------------------
create function public.enlazar_mi_ficha_de_cliente()
returns text
language sql
volatile
security definer
set search_path = ''
as $$
    update public.cliente c
    set usuario_id = u.id
    from auth.users u
    where u.id = (select auth.uid())
      and u.email_confirmed_at is not null
      and lower(c.email) = lower(u.email)
      and c.usuario_id is null
    returning c.dni_cliente;
$$;

revoke execute on function public.enlazar_mi_ficha_de_cliente() from public, anon;
grant  execute on function public.enlazar_mi_ficha_de_cliente() to authenticated;
