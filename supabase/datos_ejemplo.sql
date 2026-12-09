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
insert into public.actividad (nombre, descripcion, duracion, nivel) values
  ('Yoga',     'Posturas, respiración y relajación.',              60, 'principiante'),
  ('Crossfit', 'Entrenamiento funcional de alta intensidad.',      50, 'avanzado'),
  ('Spinning', 'Bicicleta estática con música.',                   45, 'intermedio'),
  ('Pilates',  'Fuerza del abdomen y control del cuerpo.',         55, 'principiante'),
  ('Boxeo',    'Técnica de golpeo, saco y trabajo de resistencia.', 60, 'intermedio');

-- 2. ENTRENADORES --------------------------------------------------------------
insert into public.entrenador (dni_entrenador, nombre, apellidos, telefono, email, especialidad) values
  ('00000001R', 'Lucía',  'Martín Gómez',   '600000001', 'lucia.martin@ejemplo.com',  'Yoga y pilates'),
  ('00000002W', 'Javier', 'Ruiz Herrera',   '600000002', 'javier.ruiz@ejemplo.com',   'Crossfit y boxeo'),
  ('00000003A', 'Marta',  'Sánchez Ortega', '600000003', 'marta.sanchez@ejemplo.com', 'Spinning');

-- 3. CLIENTES ------------------------------------------------------------------
insert into public.cliente (dni_cliente, nombre, apellidos, fecha_nacimiento, telefono, email, fecha_alta) values
  ('10000001G', 'Ana',    'López Pérez',     '1998-04-12', '610000001', 'ana.lopez@ejemplo.com',     '2026-09-01'),
  ('10000002M', 'Carlos', 'García Díaz',     '2001-11-30', '610000002', 'carlos.garcia@ejemplo.com', '2026-09-15'),
  ('10000003Y', 'Elena',  'Fernández Ruiz',  '1995-07-08', '610000003', 'elena.fernandez@ejemplo.com','2026-10-03'),
  ('10000004F', 'Pablo',  'Moreno Castro',   '2003-02-19', '610000004', 'pablo.moreno@ejemplo.com',  '2026-10-20'),
  ('10000005P', 'Sara',   'Jiménez Vidal',   '1999-09-25', '610000005', 'sara.jimenez@ejemplo.com',  '2026-11-05'),
  ('10000006D', 'Hugo',   'Navarro Molina',  '2000-06-14', '610000006', 'hugo.navarro@ejemplo.com',  '2026-11-28');

-- 4. CLASES --------------------------------------------------------------------
-- El código de la actividad se busca por su nombre, porque lo genera la base
-- de datos (no sabemos de antemano qué número le tocará).
insert into public.clase (fecha, hora_inicio, hora_fin, estado, codigo_actividad, dni_entrenador)
select v.fecha::date, v.inicio::time, v.fin::time, v.estado,
       a.codigo_actividad, v.dni
from (values
  -- diciembre de 2026
  ('2026-12-10', '09:00', '10:00', 'programada', 'Yoga',     '00000001R'),
  ('2026-12-10', '18:00', '18:50', 'programada', 'Crossfit', '00000002W'),
  ('2026-12-11', '19:00', '19:45', 'programada', 'Spinning', '00000003A'),
  ('2026-12-11', '10:00', '10:55', 'programada', 'Pilates',  '00000001R'),
  ('2026-12-14', '20:00', '21:00', 'programada', 'Boxeo',    '00000002W'),
  ('2026-12-15', '09:00', '10:00', 'programada', 'Yoga',     '00000001R'),
  ('2026-12-16', '19:00', '19:45', 'programada', 'Spinning', '00000003A'),
  ('2026-12-17', '18:00', '18:50', 'cancelada',  'Crossfit', '00000002W'),
  ('2026-12-18', '10:00', '10:55', 'programada', 'Pilates',  '00000001R'),
  ('2026-12-21', '20:00', '21:00', 'programada', 'Boxeo',    '00000002W'),
  ('2026-12-22', '19:00', '19:45', 'programada', 'Spinning', '00000003A'),
  ('2026-12-23', '09:00', '10:00', 'programada', 'Yoga',     '00000001R'),
  -- enero de 2027
  ('2027-01-07', '18:00', '18:50', 'programada', 'Crossfit', '00000002W'),
  ('2027-01-08', '09:00', '10:00', 'programada', 'Yoga',     '00000001R'),
  ('2027-01-12', '19:00', '19:45', 'programada', 'Spinning', '00000003A')
) as v(fecha, inicio, fin, estado, actividad, dni)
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
  ('10000001G', 'Yoga',     '2026-12-10', 'confirmada'),
  ('10000001G', 'Crossfit', '2026-12-10', 'confirmada'),
  ('10000001G', 'Spinning', '2026-12-11', 'confirmada'),
  ('10000001G', 'Pilates',  '2026-12-11', 'confirmada'),
  ('10000001G', 'Boxeo',    '2026-12-14', 'confirmada'),
  ('10000001G', 'Yoga',     '2026-12-15', 'confirmada'),
  ('10000001G', 'Spinning', '2026-12-16', 'confirmada'),
  ('10000001G', 'Pilates',  '2026-12-18', 'confirmada'),
  -- Carlos
  ('10000002M', 'Crossfit', '2026-12-10', 'confirmada'),
  ('10000002M', 'Boxeo',    '2026-12-14', 'confirmada'),
  ('10000002M', 'Boxeo',    '2026-12-21', 'confirmada'),
  ('10000002M', 'Crossfit', '2027-01-07', 'confirmada'),
  -- Elena (una reserva cancelada por ella)
  ('10000003Y', 'Yoga',     '2026-12-10', 'confirmada'),
  ('10000003Y', 'Pilates',  '2026-12-11', 'cancelada'),
  ('10000003Y', 'Yoga',     '2026-12-23', 'confirmada'),
  ('10000003Y', 'Yoga',     '2027-01-08', 'confirmada'),
  -- Sara
  ('10000005P', 'Spinning', '2026-12-11', 'confirmada'),
  ('10000005P', 'Spinning', '2026-12-16', 'confirmada'),
  ('10000005P', 'Spinning', '2026-12-22', 'confirmada'),
  -- Hugo
  ('10000006D', 'Yoga',     '2026-12-15', 'confirmada'),
  ('10000006D', 'Pilates',  '2026-12-18', 'confirmada')
) as v(dni, actividad, fecha, estado)
join public.actividad a on a.nombre = v.actividad
join public.clase c on c.codigo_actividad = a.codigo_actividad and c.fecha = v.fecha::date;

commit;
