-- =============================================================================
-- 006_reglas_del_centro.sql
-- Reglas del centro que necesita la nueva interfaz de la app (la del
-- prototipo "Centro de Entrenamiento · Reservas").
--
-- NO se crea, borra ni modifica ninguna tabla ni columna. Se cambian y
-- añaden REGLAS (funciones, triggers y políticas):
--
--   1. Reservar: hace falta haber pagado ese mes, hay 6 plazas por clase y
--      las reservas se cierran 2 horas antes de empezar. Además, las clases
--      canceladas ya no cuentan para el límite de 8 al mes.
--   2. Proponer clase: solo de lunes a viernes, de 07:00 a 12:00 o de 16:00
--      a 21:00, en el futuro y sin solaparse con otra (hay una sola sala).
--   3. Plazas libres: una función que dice cuántas plazas hay ocupadas en
--      cada clase, sin revelar QUIÉN las ocupa.
--   4. Recepción (administrador): puede crear actividades y ver todas las
--      reservas (para saber cuántas clases lleva cada cliente al mes).
--   5. Entrenadores: cuando un entrenador dado de alta por recepción crea su
--      cuenta con el mismo email, su ficha se enlaza con su cuenta.
--
-- Las horas se comparan con la hora de España (Europe/Madrid), porque el
-- servidor de la base de datos trabaja en hora UTC.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. RESERVAS: se sustituye la función del trigger "reserva_comprobar"
--    (migración 001). El trigger sigue siendo el mismo; solo cambia lo que
--    comprueba. Reglas, en el orden en que se comprueban:
--      a) la clase está programada (no cancelada);
--      b) faltan al menos 2 horas para que empiece;
--      c) el cliente ha pagado la mensualidad del mes de la clase;
--      d) quedan plazas (máximo 6 personas por clase);
--      e) el cliente no pasa de 8 clases ese mes (solo cuentan las reservas
--         confirmadas en clases programadas).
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
    v_ahora     timestamp := now() at time zone 'Europe/Madrid';
begin
    -- Solo nos interesa cuando la reserva queda "confirmada".
    if new.estado <> 'confirmada' then
        return new;
    end if;
    if tg_op = 'UPDATE' and old.estado = 'confirmada' then
        return new;  -- ya estaba confirmada: no cambia nada
    end if;

    -- "for update" bloquea la fila de la clase hasta el final: si dos
    -- personas reservan a la vez la última plaza, la segunda espera y
    -- después ve que ya no queda sitio.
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

    -- c) mensualidad pagada
    if not exists (
        select 1 from public.pago p
        where p.dni_cliente = new.dni_cliente
          and p.mes  = extract(month from v_clase.fecha)
          and p.anio = extract(year  from v_clase.fecha)
    ) then
        raise exception 'No has pagado la mensualidad de ese mes. Págala en recepción para reservar.';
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

    -- e) máximo 8 clases al mes
    select count(*) into v_del_mes
    from public.reserva r
    join public.clase c on c.codigo_clase = r.codigo_clase
    where r.dni_cliente = new.dni_cliente
      and r.estado = 'confirmada'
      and c.estado = 'programada'
      and r.codigo_clase <> new.codigo_clase
      and date_trunc('month', c.fecha) = date_trunc('month', v_clase.fecha);

    if v_del_mes >= 8 then
        raise exception 'Ya tienes 8 clases reservadas ese mes, el máximo de tu mensualidad.';
    end if;

    return new;
end;
$$;

revoke execute on function public.comprobar_reserva() from public, anon, authenticated;


-- -----------------------------------------------------------------------------
-- 2. CLASES: nuevo trigger que comprueba el horario al proponer o mover una
--    clase. Cancelar una clase siempre se puede.
-- -----------------------------------------------------------------------------
create function public.comprobar_clase()
returns trigger
language plpgsql
security definer          -- necesita ver las clases de todos los entrenadores
set search_path = ''
as $$
declare
    v_choque  public.clase%rowtype;
begin
    if new.estado <> 'programada' then
        return new;  -- cancelar: sin más comprobaciones
    end if;

    -- En el futuro (solo al crearla o al cambiarle la fecha o la hora).
    if (tg_op = 'INSERT'
        or new.fecha is distinct from old.fecha
        or new.hora_inicio is distinct from old.hora_inicio)
       and new.fecha + new.hora_inicio <= now() at time zone 'Europe/Madrid' then
        raise exception 'La clase tiene que ser en una fecha y hora futuras.';
    end if;

    -- De lunes (1) a viernes (5).
    if extract(isodow from new.fecha) > 5 then
        raise exception 'El centro solo abre de lunes a viernes.';
    end if;

    -- Dentro de una de las dos franjas del horario.
    if not (   (new.hora_inicio >= time '07:00' and new.hora_fin <= time '12:00')
            or (new.hora_inicio >= time '16:00' and new.hora_fin <= time '21:00')) then
        raise exception 'La clase (% – %) queda fuera del horario: lunes a viernes de 07:00 a 12:00 y de 16:00 a 21:00.',
            to_char(new.hora_inicio, 'HH24:MI'), to_char(new.hora_fin, 'HH24:MI');
    end if;

    -- Una sola sala: no puede solaparse con otra clase programada ese día.
    -- El bloqueo evita que dos entrenadores ocupen el mismo hueco a la vez.
    perform pg_advisory_xact_lock(hashtext('clase ' || new.fecha::text));

    select * into v_choque
    from public.clase c
    where c.fecha = new.fecha
      and c.estado = 'programada'
      and c.codigo_clase is distinct from new.codigo_clase
      and c.hora_inicio < new.hora_fin
      and new.hora_inicio < c.hora_fin
    limit 1;

    if found then
        raise exception 'La sala está ocupada de % a %.',
            to_char(v_choque.hora_inicio, 'HH24:MI'), to_char(v_choque.hora_fin, 'HH24:MI');
    end if;

    return new;
end;
$$;

revoke execute on function public.comprobar_clase() from public, anon, authenticated;

create trigger clase_comprobar
before insert or update of fecha, hora_inicio, hora_fin, estado on public.clase
for each row execute function public.comprobar_clase();


-- -----------------------------------------------------------------------------
-- 3. PLAZAS OCUPADAS: un cliente solo puede ver SUS reservas (RLS), así que
--    no podría saber cuántas plazas quedan. Esta función devuelve solo el
--    número de plazas ocupadas por clase, nunca quién las ocupa.
--    Uso desde la web: clienteSupabase.rpc('plazas_ocupadas', { p_desde, p_hasta })
--    Está en "public" a propósito, para que la web pueda llamarla.
-- -----------------------------------------------------------------------------
create function public.plazas_ocupadas(p_desde date, p_hasta date)
returns table (codigo_clase bigint, ocupadas integer)
language sql
stable
security definer
set search_path = ''
as $$
    select r.codigo_clase, count(*)::integer
    from public.reserva r
    join public.clase c on c.codigo_clase = r.codigo_clase
    where r.estado = 'confirmada'
      and c.fecha between p_desde and p_hasta
    group by r.codigo_clase;
$$;

revoke execute on function public.plazas_ocupadas(date, date) from public, anon;
grant  execute on function public.plazas_ocupadas(date, date) to authenticated;


-- -----------------------------------------------------------------------------
-- 4. RECEPCIÓN (administrador, ver migración 004).
-- -----------------------------------------------------------------------------
create policy "actividad: admin puede crear"
on public.actividad for insert
to authenticated
with check (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');

create policy "reserva: admin ve todas"
on public.reserva for select
to authenticated
using (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');


-- -----------------------------------------------------------------------------
-- 5. ENLAZAR LA FICHA DEL ENTRENADOR CON SU CUENTA.
--    Recepción da de alta al entrenador con su email. Cuando él crea su
--    cuenta con ese mismo email y lo CONFIRMA, la web llama a esta función y
--    su ficha queda enlazada (entrenador.usuario_id = su cuenta).
--    Se exige el email confirmado para que nadie pueda "quedarse" con la
--    ficha de otro registrándose con su email.
--    Devuelve el DNI del entrenador enlazado, o null si no había nada que
--    enlazar.
-- -----------------------------------------------------------------------------
create function public.enlazar_mi_ficha_de_entrenador()
returns text
language sql
volatile
security definer
set search_path = ''
as $$
    update public.entrenador e
    set usuario_id = u.id
    from auth.users u
    where u.id = (select auth.uid())
      and u.email_confirmed_at is not null
      and lower(e.email) = lower(u.email)
      and e.usuario_id is null
    returning e.dni_entrenador;
$$;

revoke execute on function public.enlazar_mi_ficha_de_entrenador() from public, anon;
grant  execute on function public.enlazar_mi_ficha_de_entrenador() to authenticated;
