-- =============================================================================
-- 007_suscripciones.sql
-- Nuevo modelo E-R (docs/modelo-er.png): aparece la entidad SUSCRIPCIÓN.
--
--   suscripcion 1 ── N pago   (relación "corresponde")
--
-- Hay 3 tipos de suscripción y cada una permite un número de clases al mes:
--   básica: 4 · estándar: 8 · premium: 12
-- Cada pago mensual dice qué suscripción se paga ese mes (pago.codigo_suscripcion),
-- y eso decide cuántas clases puede reservar el cliente en ese mes.
--
-- Además, los clientes pueden pagar su mensualidad desde la app (antes solo
-- la registraba recepción).
--
-- Cambios en la estructura:
--   1. Tabla nueva "suscripcion" con los 3 tipos.
--   2. Columna nueva "pago.codigo_suscripcion" (clave ajena a suscripcion).
--      Los pagos que ya existían pasan a ser de la suscripción estándar
--      (8 clases), que era lo que se pagaba hasta ahora.
-- Cambios en las reglas:
--   3. Seguridad (RLS) de "suscripcion": cualquiera puede ver los tipos y
--      precios; solo se cambian desde el panel de Supabase.
--   4. El cliente puede registrar SU pago. Un trigger pone el importe a
--      partir del precio de la suscripción (nadie puede pagar de menos) y
--      solo deja pagar el mes actual o el siguiente.
--   5. El límite de clases al mes ya no es siempre 8: es el de la
--      suscripción pagada ese mes.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. SUSCRIPCIÓN
-- -----------------------------------------------------------------------------
create table public.suscripcion (
    codigo_suscripcion  bigint generated always as identity primary key,
    tipo                text not null unique
                        check (tipo in ('basica', 'estandar', 'premium')),
    descripcion         text,
    precio_mensual      numeric(8, 2) not null check (precio_mensual > 0),
    max_clases_mes      integer not null check (max_clases_mes > 0)
);

insert into public.suscripcion (tipo, descripcion, precio_mensual, max_clases_mes) values
    ('basica',   'Para empezar: una clase por semana.',          39.00,  4),
    ('estandar', 'Dos clases por semana.',                        65.00,  8),
    ('premium',  'Para entrenar a fondo: tres clases por semana.', 89.00, 12);


-- -----------------------------------------------------------------------------
-- 2. PAGO.codigo_suscripcion   suscripcion 1 ── N pago
--    Se añade vacía, se rellena con "estándar" en los pagos que ya había y
--    después se hace obligatoria (not null).
--    ON DELETE RESTRICT: no se puede borrar una suscripción que tenga pagos.
-- -----------------------------------------------------------------------------
alter table public.pago
    add column codigo_suscripcion bigint
    references public.suscripcion (codigo_suscripcion)
    on delete restrict;

update public.pago
set codigo_suscripcion = (select codigo_suscripcion from public.suscripcion where tipo = 'estandar')
where codigo_suscripcion is null;

alter table public.pago alter column codigo_suscripcion set not null;

-- Índice para buscar rápido "los pagos de una suscripción" (clave ajena).
create index pago_codigo_suscripcion_idx on public.pago (codigo_suscripcion);


-- -----------------------------------------------------------------------------
-- 3. SEGURIDAD DE "suscripcion": catálogo público, como "actividad".
--    Sin políticas de insert/update/delete: los tipos y precios solo se
--    cambian desde el panel de Supabase.
-- -----------------------------------------------------------------------------
alter table public.suscripcion enable row level security;

create policy "suscripcion: cualquiera puede verlas"
on public.suscripcion for select
to anon, authenticated
using (true);


-- -----------------------------------------------------------------------------
-- 4. EL CLIENTE PAGA DESDE LA APP
--    Política: cada cliente solo puede crear pagos A SU NOMBRE.
--    Trigger "pago_preparar": antes de guardar cualquier pago
--      - pone el importe = precio de la suscripción elegida;
--      - pone la fecha de pago = hoy (salvo desde el panel de Supabase);
--      - si es un cliente (no recepción ni el panel), solo deja pagar el
--        mes actual o el siguiente.
--    No hace falta "security definer": la tabla suscripcion la puede leer
--    cualquiera.
-- -----------------------------------------------------------------------------
create policy "pago: cliente paga su mensualidad"
on public.pago for insert
to authenticated
with check (dni_cliente = (select privado.mi_dni_cliente()));

create function public.preparar_pago()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
    v_hoy        date := (now() at time zone 'Europe/Madrid')::date;
    v_mes_pago   date := make_date(new.anio, new.mes, 1);
    v_mes_actual date := date_trunc('month', v_hoy)::date;
begin
    select precio_mensual into new.importe
    from public.suscripcion
    where codigo_suscripcion = new.codigo_suscripcion;

    if new.importe is null then
        raise exception 'Esa suscripción no existe.';
    end if;

    -- Desde el panel de Supabase (sin usuario conectado) se respetan la
    -- fecha y el mes que se escriban: sirve para cargar pagos antiguos.
    if (select auth.uid()) is null then
        return new;
    end if;

    new.fecha_pago := v_hoy;

    if coalesce((select auth.jwt()) -> 'app_metadata' ->> 'rol', '') <> 'admin'
       and v_mes_pago not in (v_mes_actual, (v_mes_actual + interval '1 month')::date) then
        raise exception 'Solo puedes pagar el mes actual o el siguiente.';
    end if;

    return new;
end;
$$;

revoke execute on function public.preparar_pago() from public, anon, authenticated;

create trigger pago_preparar
before insert on public.pago
for each row execute function public.preparar_pago();


-- -----------------------------------------------------------------------------
-- 5. RESERVAS: el límite de clases al mes sale de la suscripción pagada.
--    Se sustituye la función del trigger "reserva_comprobar" (migración 006).
--    Todo lo demás queda igual: clase programada, 2 horas de antelación,
--    mes pagado y 6 plazas.
-- -----------------------------------------------------------------------------
create or replace function public.comprobar_reserva()
returns trigger
language plpgsql
security definer          -- necesita ver todas las reservas, no solo las mías
set search_path = ''
as $$
declare
    v_clase     public.clase%rowtype;
    v_ocupadas  integer;
    v_del_mes   integer;
    v_maximo    integer;
    v_tipo      text;
    v_ahora     timestamp := now() at time zone 'Europe/Madrid';
begin
    if new.estado <> 'confirmada' then
        return new;
    end if;
    if tg_op = 'UPDATE' and old.estado = 'confirmada' then
        return new;
    end if;

    select * into v_clase
    from public.clase
    where codigo_clase = new.codigo_clase
    for update;

    -- a) clase programada
    if v_clase.estado <> 'programada' then
        raise exception 'Esta clase está cancelada.';
    end if;

    -- b) al menos 2 horas de antelación
    if v_clase.fecha + v_clase.hora_inicio - interval '2 hours' <= v_ahora then
        raise exception 'Las reservas se cierran 2 horas antes. Esta clase empieza a las %.',
            to_char(v_clase.hora_inicio, 'HH24:MI');
    end if;

    -- c) mensualidad pagada: de ella sale la suscripción de ese mes
    select s.max_clases_mes, s.tipo into v_maximo, v_tipo
    from public.pago p
    join public.suscripcion s on s.codigo_suscripcion = p.codigo_suscripcion
    where p.dni_cliente = new.dni_cliente
      and p.mes  = extract(month from v_clase.fecha)
      and p.anio = extract(year  from v_clase.fecha);

    if v_maximo is null then
        raise exception 'No has pagado la mensualidad de ese mes. Págala en la pestaña Pagos para reservar.';
    end if;

    -- d) plazas: 6 por clase
    select count(*) into v_ocupadas
    from public.reserva r
    where r.codigo_clase = new.codigo_clase
      and r.estado = 'confirmada'
      and r.dni_cliente <> new.dni_cliente;

    if v_ocupadas >= 6 then
        raise exception 'Clase completa: 6 de 6 plazas.';
    end if;

    -- e) máximo de clases al mes según la suscripción
    select count(*) into v_del_mes
    from public.reserva r
    join public.clase c on c.codigo_clase = r.codigo_clase
    where r.dni_cliente = new.dni_cliente
      and r.estado = 'confirmada'
      and c.estado = 'programada'
      and r.codigo_clase <> new.codigo_clase
      and date_trunc('month', c.fecha) = date_trunc('month', v_clase.fecha);

    if v_del_mes >= v_maximo then
        raise exception 'Ya tienes % clases reservadas ese mes, el máximo de tu suscripción %.',
            v_maximo, case v_tipo when 'basica' then 'básica' when 'estandar' then 'estándar' else v_tipo end;
    end if;

    return new;
end;
$$;

revoke execute on function public.comprobar_reserva() from public, anon, authenticated;
