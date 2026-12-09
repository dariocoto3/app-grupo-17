-- =============================================================================
-- datos_ejemplo.sql
-- Datos de prueba para enseñar la app (por ejemplo, en la exposición).
--
-- NO es una migración: no cambia la estructura de la base de datos, solo
-- añade filas. Por eso no está en supabase/migraciones/.
--
-- Todo es inventado: nombres, DNI, teléfonos y correos (@ejemplo.com).
-- Los entrenadores y clientes de ejemplo NO tienen cuenta para iniciar
-- sesión (usuario_id vacío): solo sirven para que las tablas tengan datos.
--
-- Se ejecuta una sola vez, en el SQL Editor del panel de Supabase. Si se
-- ejecuta dos veces, fallará por datos repetidos (nombres, DNI y correos son
-- únicos) y no se añadirá nada, porque va todo en una transacción.
-- Las fechas de las clases son de diciembre de 2026 y enero de 2027, todas
-- de lunes a viernes y dentro del horario (lo exige la migración 006).
-- Para poder reservar hace falta haber pagado ese mes: por eso Carlos y
-- Elena tienen también pagado enero. Las suscripciones (básica, estándar y
-- premium) las crea la migración 007, así que hay que aplicarla antes.
-- =============================================================================

begin;

-- 1. ACTIVIDADES ---------------------------------------------------------------
-- Las del centro. Cada entrenador puede dar cualquiera, aunque al principio
-- cada uno tiene las suyas (ver las clases de abajo).
insert into public.actividad (nombre, descripcion, duracion, nivel) values
  ('Fuerza avanzada',          'Trabajo con cargas altas y técnica de los grandes levantamientos.', 60, 'avanzado'),
  ('Fuerza general',           'Fuerza para todo el cuerpo, con progresión adaptada a cada uno.',   60, 'intermedio'),
  ('Movilidad y core',         'Movilidad articular y abdomen profundo para moverte mejor.',        45, 'principiante'),
  ('Readaptación de lesiones', 'Vuelta segura al entrenamiento después de una lesión.',             60, 'principiante'),
  ('Fuerza para embarazadas',  'Fuerza suave y segura durante el embarazo.',                        45, 'principiante'),
  ('Pilates',                  'Control, postura y fuerza del centro del cuerpo.',                  55, 'principiante'),
  ('Yoga',                     'Posturas, respiración y relajación.',                               60, 'principiante');

-- 2. ENTRENADORES --------------------------------------------------------------
-- Los tres del grupo. En el proyecto real los dio de alta recepción con su
-- email de verdad; aquí van con correos de ejemplo. "on conflict do nothing":
-- si ya existen, no se tocan.
insert into public.entrenador (dni_entrenador, nombre, apellidos, telefono, email, especialidad) values
  ('00000000B', 'Nicolás', 'Barizo Riveira',   '600000001', 'nicolas@ejemplo.com', 'Fuerza'),
  ('00000000W', 'Gonzalo', 'Alonso Rodríguez', '600000002', 'gonzalo@ejemplo.com', 'Movilidad y readaptación'),
  ('00000000A', 'Darío',   'Coto Flórez',      '600000003', 'dario@ejemplo.com',   'Embarazo, pilates y yoga')
on conflict do nothing;

-- 3. CLIENTES ------------------------------------------------------------------
insert into public.cliente (dni_cliente, nombre, apellidos, fecha_nacimiento, telefono, email, fecha_alta) values
  ('10000001G', 'Ana',    'López Pérez',     '1998-04-12', '610000001', 'ana.lopez@ejemplo.com',     '2026-09-01'),
  ('10000002M', 'Carlos', 'García Díaz',     '2001-11-30', '610000002', 'carlos.garcia@ejemplo.com', '2026-09-15'),
  ('10000003Y', 'Elena',  'Fernández Ruiz',  '1995-07-08', '610000003', 'elena.fernandez@ejemplo.com','2026-10-03'),
  ('10000004F', 'Pablo',  'Moreno Castro',   '2003-02-19', '610000004', 'pablo.moreno@ejemplo.com',  '2026-10-20'),
  ('10000005P', 'Sara',   'Jiménez Vidal',   '1999-09-25', '610000005', 'sara.jimenez@ejemplo.com',  '2026-11-05'),
  ('10000006D', 'Hugo',   'Navarro Molina',  '2000-06-14', '610000006', 'hugo.navarro@ejemplo.com',  '2026-11-28');

-- 4. CLASES --------------------------------------------------------------------
-- Nicolás: fuerza avanzada y general · Gonzalo: movilidad y core, readaptación
-- de lesiones · Darío: fuerza para embarazadas, pilates y yoga.
-- La hora de fin se calcula con la duración de la actividad, y el código de
-- la actividad se busca por su nombre (lo genera la base de datos).
insert into public.clase (fecha, hora_inicio, hora_fin, codigo_actividad, dni_entrenador)
select v.fecha::date, v.inicio::time, v.inicio::time + make_interval(mins => a.duracion),
       a.codigo_actividad, v.dni
from (values
('2026-12-10','11:00','Fuerza avanzada','00000000B'),
('2026-12-10','17:00','Fuerza general','00000000B'),
('2026-12-10','19:00','Movilidad y core','00000000W'),
('2026-12-11','09:00','Readaptación de lesiones','00000000W'),
('2026-12-11','11:00','Fuerza para embarazadas','00000000A'),
('2026-12-11','17:00','Pilates','00000000A'),
('2026-12-14','11:00','Yoga','00000000A'),
('2026-12-14','17:00','Fuerza avanzada','00000000B'),
('2026-12-14','19:00','Fuerza general','00000000B'),
('2026-12-15','09:00','Movilidad y core','00000000W'),
('2026-12-15','11:00','Readaptación de lesiones','00000000W'),
('2026-12-15','17:00','Fuerza para embarazadas','00000000A'),
('2026-12-16','11:00','Pilates','00000000A'),
('2026-12-16','17:00','Yoga','00000000A'),
('2026-12-16','19:00','Fuerza avanzada','00000000B'),
('2026-12-17','09:00','Fuerza general','00000000B'),
('2026-12-17','11:00','Movilidad y core','00000000W'),
('2026-12-17','17:00','Readaptación de lesiones','00000000W'),
('2026-12-18','11:00','Fuerza para embarazadas','00000000A'),
('2026-12-18','17:00','Pilates','00000000A'),
('2026-12-18','19:00','Yoga','00000000A'),
('2026-12-21','09:00','Fuerza avanzada','00000000B'),
('2026-12-21','11:00','Fuerza general','00000000B'),
('2026-12-21','17:00','Movilidad y core','00000000W'),
('2026-12-22','11:00','Readaptación de lesiones','00000000W'),
('2026-12-22','17:00','Fuerza para embarazadas','00000000A'),
('2026-12-22','19:00','Pilates','00000000A'),
('2026-12-23','09:00','Yoga','00000000A'),
('2026-12-23','11:00','Fuerza avanzada','00000000B'),
('2026-12-23','17:00','Fuerza general','00000000B'),
('2027-01-07','11:00','Movilidad y core','00000000W'),
('2027-01-07','17:00','Readaptación de lesiones','00000000W'),
('2027-01-07','19:00','Fuerza para embarazadas','00000000A'),
('2027-01-08','09:00','Pilates','00000000A'),
('2027-01-08','11:00','Yoga','00000000A'),
('2027-01-08','17:00','Fuerza avanzada','00000000B'),
('2027-01-11','11:00','Fuerza general','00000000B'),
('2027-01-11','17:00','Movilidad y core','00000000W'),
('2027-01-11','19:00','Readaptación de lesiones','00000000W'),
('2027-01-12','09:00','Fuerza para embarazadas','00000000A'),
('2027-01-12','11:00','Pilates','00000000A'),
('2027-01-12','17:00','Yoga','00000000A'),
('2027-01-13','11:00','Fuerza avanzada','00000000B'),
('2027-01-13','17:00','Fuerza general','00000000B'),
('2027-01-13','19:00','Movilidad y core','00000000W'),
('2027-01-14','09:00','Readaptación de lesiones','00000000W'),
('2027-01-14','11:00','Fuerza para embarazadas','00000000A'),
('2027-01-14','17:00','Pilates','00000000A'),
('2027-01-15','11:00','Yoga','00000000A'),
('2027-01-15','17:00','Fuerza avanzada','00000000B'),
('2027-01-15','19:00','Fuerza general','00000000B')

) as v(fecha, inicio, actividad, dni)
join public.actividad a on a.nombre = v.actividad;

-- 5. PAGOS ---------------------------------------------------------------------
-- Cada pago dice qué suscripción se paga ese mes (se busca por su tipo).
-- El importe lo pone la base de datos a partir del precio de la suscripción.
-- Sara tiene la básica (4 clases), Hugo la premium (12) y el resto la estándar (8).
insert into public.pago (fecha_pago, mes, anio, importe, metodo_pago, dni_cliente, codigo_suscripcion)
select v.fecha::date, v.mes, v.anio, s.precio_mensual, v.metodo, v.dni, s.codigo_suscripcion
from (values
  ('2026-11-01', 11, 2026, 'tarjeta',       '10000001G', 'estandar'),
  ('2026-11-02', 11, 2026, 'bizum',         '10000002M', 'estandar'),
  ('2026-11-03', 11, 2026, 'transferencia', '10000003Y', 'estandar'),
  ('2026-11-05', 11, 2026, 'efectivo',      '10000004F', 'estandar'),
  ('2026-11-05', 11, 2026, 'tarjeta',       '10000005P', 'basica'),
  ('2026-12-01', 12, 2026, 'tarjeta',       '10000001G', 'estandar'),
  ('2026-12-01', 12, 2026, 'bizum',         '10000002M', 'estandar'),
  ('2026-12-02', 12, 2026, 'transferencia', '10000003Y', 'estandar'),
  ('2026-12-03', 12, 2026, 'tarjeta',       '10000005P', 'basica'),
  ('2026-12-01', 12, 2026, 'efectivo',      '10000006D', 'premium'),
  ('2026-12-09',  1, 2027, 'bizum',         '10000002M', 'estandar'),
  ('2026-12-09',  1, 2027, 'transferencia', '10000003Y', 'estandar')
) as v(fecha, mes, anio, metodo, dni, tipo)
join public.suscripcion s on s.tipo = v.tipo;

-- 6. RESERVAS ------------------------------------------------------------------
-- La clase se busca por actividad + fecha. El trigger comprobar_reserva sigue
-- funcionando aquí: si algo incumpliera las reglas (clase cancelada o pasada,
-- más clases de las de su suscripción…), todo el archivo fallaría y no se
-- guardaría nada.
insert into public.reserva (dni_cliente, codigo_clase, estado, asistencia)
select v.dni, c.codigo_clase, v.estado, false
from (values
  -- Ana (estándar): 8 clases en diciembre, justo en el límite (una novena daría error).
  ('10000001G', 'Fuerza avanzada',          '2026-12-10', 'confirmada'),
  ('10000001G', 'Fuerza general',           '2026-12-10', 'confirmada'),
  ('10000001G', 'Pilates',                  '2026-12-11', 'confirmada'),
  ('10000001G', 'Yoga',                     '2026-12-14', 'confirmada'),
  ('10000001G', 'Movilidad y core',         '2026-12-15', 'confirmada'),
  ('10000001G', 'Yoga',                     '2026-12-16', 'confirmada'),
  ('10000001G', 'Fuerza general',           '2026-12-17', 'confirmada'),
  ('10000001G', 'Pilates',                  '2026-12-18', 'confirmada'),
  -- Carlos
  ('10000002M', 'Fuerza avanzada',          '2026-12-10', 'confirmada'),
  ('10000002M', 'Fuerza avanzada',          '2026-12-14', 'confirmada'),
  ('10000002M', 'Fuerza general',           '2026-12-21', 'confirmada'),
  ('10000002M', 'Fuerza general',           '2027-01-11', 'confirmada'),
  -- Elena (una reserva cancelada por ella)
  ('10000003Y', 'Yoga',                     '2026-12-14', 'confirmada'),
  ('10000003Y', 'Pilates',                  '2026-12-11', 'cancelada'),
  ('10000003Y', 'Yoga',                     '2027-01-08', 'confirmada'),
  -- Sara (básica: 4 clases al mes)
  ('10000005P', 'Movilidad y core',         '2026-12-15', 'confirmada'),
  ('10000005P', 'Readaptación de lesiones', '2026-12-17', 'confirmada'),
  ('10000005P', 'Movilidad y core',         '2026-12-21', 'confirmada')
) as v(dni, actividad, fecha, estado)
join public.actividad a on a.nombre = v.actividad
join public.clase c on c.codigo_actividad = a.codigo_actividad and c.fecha = v.fecha::date;

commit;
