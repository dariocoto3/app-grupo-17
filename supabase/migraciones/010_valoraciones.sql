-- =====================================================================
-- 010_valoraciones.sql
-- Encuesta de satisfacción: después de una clase, cada cliente que estaba
-- apuntado puede puntuarla de 1 a 5 estrellas y dejar un comentario.
--
-- Con esas notas se calcula la valoración media de cada entrenador
-- (página «Quiénes somos») y de cada actividad (ficha de la clase).
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1 · TABLA valoracion
-- Una valoración por reserva: la clave primaria es la misma que la de
-- reserva (cliente + clase), y apunta a ella. Así es imposible valorar
-- una clase a la que no te apuntaste, y nadie puede valorar dos veces.
-- ---------------------------------------------------------------------
create table public.valoracion (
    dni_cliente    text     not null,
    codigo_clase   bigint   not null,
    puntuacion     smallint not null check (puntuacion between 1 and 5),
    comentario     text     check (char_length(comentario) <= 300),
    fecha          timestamptz not null default now(),
    primary key (dni_cliente, codigo_clase),
    foreign key (dni_cliente, codigo_clase)
        references public.reserva (dni_cliente, codigo_clase)
        on update cascade
        on delete cascade
);

comment on table public.valoracion is
  'Encuesta de satisfacción: nota de 1 a 5 (y comentario opcional) de un cliente a una clase a la que fue.';

alter table public.valoracion enable row level security;


-- ---------------------------------------------------------------------
-- 2 · REGLAS (trigger)
-- Solo se puede valorar:
--   · una reserva confirmada (no cancelada),
--   · de una clase que no se canceló,
--   · cuando la clase ya ha terminado (hora de Madrid),
--   · y como mucho 30 días después.
-- Al cambiar una valoración no se puede cambiar de quién ni de qué clase es.
-- ---------------------------------------------------------------------
create or replace function public.comprobar_valoracion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_estado_reserva text;
    v_clase          public.clase%rowtype;
    v_fin            timestamp;
    v_ahora          timestamp := now() at time zone 'Europe/Madrid';
begin
    if tg_op = 'UPDATE' and (new.dni_cliente <> old.dni_cliente or new.codigo_clase <> old.codigo_clase) then
        raise exception 'No se puede cambiar de qué clase es una valoración.';
    end if;

    select estado into v_estado_reserva
    from public.reserva
    where dni_cliente = new.dni_cliente and codigo_clase = new.codigo_clase;

    if v_estado_reserva is distinct from 'confirmada' then
        raise exception 'Solo se puede valorar una clase a la que estabas apuntado.';
    end if;

    select * into v_clase from public.clase where codigo_clase = new.codigo_clase;

    if v_clase.estado <> 'programada' then
        raise exception 'Esta clase se canceló: no se puede valorar.';
    end if;

    v_fin := v_clase.fecha + v_clase.hora_fin;
    if v_fin > v_ahora then
        raise exception 'Solo se puede valorar una clase cuando ya ha terminado.';
    end if;
    if v_fin < v_ahora - interval '30 days' then
        raise exception 'Solo se puede valorar una clase durante los 30 días siguientes.';
    end if;

    new.fecha := now();
    return new;
end;
$$;

revoke execute on function public.comprobar_valoracion() from public, anon, authenticated;

create trigger valoracion_comprobar
before insert or update on public.valoracion
for each row execute function public.comprobar_valoracion();


-- ---------------------------------------------------------------------
-- 3 · POLÍTICAS RLS (quién puede ver y escribir cada fila)
-- ---------------------------------------------------------------------
-- El cliente ve, crea y cambia solo las suyas. No hay política de borrar.
create policy "valoracion: el cliente ve las suyas"
on public.valoracion for select
to authenticated
using (dni_cliente = (select privado.mi_dni_cliente()));

create policy "valoracion: el cliente valora sus clases"
on public.valoracion for insert
to authenticated
with check (dni_cliente = (select privado.mi_dni_cliente()));

create policy "valoracion: el cliente cambia las suyas"
on public.valoracion for update
to authenticated
using (dni_cliente = (select privado.mi_dni_cliente()))
with check (dni_cliente = (select privado.mi_dni_cliente()));

-- El entrenador ve las de las clases que imparte (la web las enseña sin nombre).
create policy "valoracion: el entrenador ve las de sus clases"
on public.valoracion for select
to authenticated
using ((select privado.es_clase_mia(codigo_clase)));

-- Recepción las ve todas.
create policy "valoracion: admin ve todas"
on public.valoracion for select
to authenticated
using (((select auth.jwt()) -> 'app_metadata' ->> 'rol') = 'admin');


-- ---------------------------------------------------------------------
-- 4 · MEDIAS PÚBLICAS: valoraciones_resumen()
-- Para «Quiénes somos» (que se ve sin iniciar sesión) y para la ficha de
-- las clases. Solo devuelve medias y cuántas notas hay, agrupadas por
-- entrenador y actividad: nunca quién puntuó ni los comentarios.
-- ---------------------------------------------------------------------
create or replace function public.valoraciones_resumen()
returns table (dni_entrenador text, codigo_actividad bigint, media numeric, total bigint)
language sql
stable
security definer
set search_path = ''
as $$
    select c.dni_entrenador, c.codigo_actividad,
           round(avg(v.puntuacion), 2) as media,
           count(*)                    as total
    from public.valoracion v
    join public.clase c on c.codigo_clase = v.codigo_clase
    group by c.dni_entrenador, c.codigo_actividad;
$$;

revoke execute on function public.valoraciones_resumen() from public;
grant  execute on function public.valoraciones_resumen() to anon, authenticated;
