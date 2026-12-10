# CLAUDE.md — App del grupo 17

## Qué es la app

Aplicación web para un **centro de entrenamiento**:

- Los **clientes** pagan cada mes una **suscripción** que decide cuántas
  clases pueden reservar ese mes: **básica** (4 clases, 30 €), **estándar**
  (8 clases, 55 €) o **premium** (12 clases, 80 €). Pagan desde la propia app
  (pestaña **Pagos**; es un pago simulado).
- Los **entrenadores** proponen **clases** (con fecha y hora) de distintas
  **actividades**. Las del centro: fuerza avanzada y fuerza general (Nicolás
  Barizo); movilidad y core y readaptación de lesiones (Gonzalo Alonso); fuerza
  para embarazadas, pilates y yoga (Darío Coto). Es solo el reparto inicial:
  cualquier entrenador puede proponer clases de cualquier actividad.
- Los clientes se **apuntan (reservan)** a las clases que quieran, dentro del
  límite de su suscripción, y pueden cancelar la reserva.

## Miembros del grupo 17

- Darío
- Nico
- Gonzalo

## Tecnología

- **Página estática**: HTML + CSS + JavaScript "a pelo", **sin compilación**
  (nada de npm, bundlers, React, etc.). Lo que hay en el repositorio es
  exactamente lo que se publica.
- **Supabase** como base de datos (PostgreSQL) y autenticación.
  La librería `supabase-js` se carga **desde un CDN** con una etiqueta
  `<script>`, no se instala.
- **Cloudflare Pages** para publicar la web.
- Las migraciones SQL están en `supabase/migraciones/`, numeradas en orden
  (`001_...sql`, `002_...sql`, …).

## Conexión a Supabase

- Organización: **GRUPO-17** (plan gratuito)
- Proyecto: **app-grupo-17** (ref. `abrhjlgknclqcvfoqjxr`), región `eu-west-3` (París)
- **Project URL:** `https://abrhjlgknclqcvfoqjxr.supabase.co`
- **Publishable key:** `sb_publishable_91gJTboRo8mgOd6RtNX6XA_cmBEuHwV`

Estos dos valores son **públicos por diseño** y se pueden poner en el
JavaScript de la web:

```html
<script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.119.2/dist/umd/supabase.js"></script>
<script>
  const clienteSupabase = window.supabase.createClient(
    'https://abrhjlgknclqcvfoqjxr.supabase.co',
    'sb_publishable_91gJTboRo8mgOd6RtNX6XA_cmBEuHwV'
  );
</script>
```

Migraciones aplicadas en el proyecto: `001_tablas`, `002_seguridad`,
`003_funciones_privadas`, `004_administrador`,
`005_politicas_admin_formato`, `006_reglas_del_centro`, `007_suscripciones`,
`008_recepcion_altas_y_bajas`, `009_fotos_de_perfil`, `010_valoraciones`.

## Modelo de datos (resumen)

El diagrama original está en `docs/modelo-er.png`. Nombres de tablas y columnas
en español, en minúsculas y sin tildes.

| Tabla        | Clave primaria                  | Claves foráneas                                   |
|--------------|---------------------------------|---------------------------------------------------|
| `actividad`  | `codigo_actividad`              | —                                                 |
| `entrenador` | `dni_entrenador`                | `usuario_id` → `auth.users`                       |
| `cliente`    | `dni_cliente`                   | `usuario_id` → `auth.users`                       |
| `clase`      | `codigo_clase`                  | `codigo_actividad` → actividad, `dni_entrenador` → entrenador |
| `suscripcion`| `codigo_suscripcion`            | —                                                 |
| `pago`       | `codigo_pago`                   | `dni_cliente` → cliente, `codigo_suscripcion` → suscripcion |
| `reserva`    | (`dni_cliente`, `codigo_clase`) | `dni_cliente` → cliente, `codigo_clase` → clase   |
| `valoracion` | (`dni_cliente`, `codigo_clase`) | (`dni_cliente`, `codigo_clase`) → reserva          |

Relaciones:

- Una **actividad** se programa en muchas **clases** (1:N).
- Un **entrenador** imparte muchas **clases** (1:N).
- Un **cliente** realiza muchos **pagos** (1:N).
- Una **suscripción** corresponde a muchos **pagos** (1:N): cada pago dice qué
  suscripción se paga ese mes.
- **Clientes** y **clases** son N:M, resuelto con la tabla **reserva**.
- Una **reserva** puede tener una **valoración** (1:0..1): la encuesta de
  satisfacción de esa clase.

Reglas de negocio implementadas en la base de datos:

- Un cliente no puede tener más reservas confirmadas en clases programadas
  de un mes que las `max_clases_mes` de la suscripción pagada ese mes
  (las clases canceladas no cuentan).
- Solo se puede reservar una clase `programada`, hasta **2 horas antes** de
  que empiece, y si el cliente ha **pagado la mensualidad** de ese mes.
- **6 plazas** por clase.
- Las clases son de **lunes a viernes**, de 07:00 a 12:00 o de 16:00 a 21:00,
  en el futuro y **sin solaparse** (hay una sola sala).
- Un pago por cliente y mes. El **importe lo pone la base de datos** (trigger
  `pago_preparar`) a partir del precio de la suscripción. Un cliente solo
  puede pagar a su nombre, y solo el mes actual o el siguiente; recepción
  puede registrar cualquier mes.
- Los tipos y precios de las suscripciones solo se cambian desde el panel de
  Supabase. Precios actuales: 30 €, 55 € y 80 € (cambiados en diciembre de 2026;
  la migración 007 los creó con 30, 60 y 90 €). Los pagos ya hechos conservan
  el importe que se pagó.

Estas reglas están en los triggers `comprobar_reserva`, `comprobar_clase` y
`pago_preparar` (migraciones `006_reglas_del_centro` y `007_suscripciones`). La web también las conoce (constantes al
principio de la lógica de `index.html`), pero solo para avisar antes: quien
manda es la base de datos.

Funciones que la web llama con `rpc` (están en `public` a propósito):

- `plazas_ocupadas(p_desde, p_hasta)`: plazas ocupadas por clase, sin decir
  quién las ocupa.
- `valoraciones_resumen()`: media y número de valoraciones por entrenador y
  actividad (la puede llamar cualquiera, también sin sesión).
- `enlazar_mi_ficha_de_entrenador()` y `enlazar_mi_ficha_de_cliente()`:
  enlazan la ficha que dio de alta recepción con la cuenta de esa persona
  (mismo email, ya confirmado).

Administrador: un usuario cuya cuenta lleva `"rol": "admin"` en
`app_metadata` (solo se pone desde el panel de Supabase). Puede ver todos los
clientes, pagos y reservas, registrar pagos, crear actividades, dar de alta y
modificar clientes y entrenadores, y darlos de baja (migraciones
`004_administrador`, `006_reglas_del_centro` y `008_recepcion_altas_y_bajas`).
En la web son las pestañas de recepción.

Bajas (migración 008): no se borra a nadie, se pone `fecha_baja` en
`cliente` o `entrenador` (vacía = activo). Solo recepción la cambia. Al dar de
baja se cancelan las reservas futuras del cliente o las clases futuras del
entrenador. Quien está de baja no puede reservar, pagar ni programar clases.
Un cliente dado de alta por recepción enlaza su ficha al crear su cuenta con
el mismo email (`enlazar_mi_ficha_de_cliente()`).

Pantallas de la web (todo en `index.html`):

- Sin sesión: **Inicio** (con el acceso), **Planes y tarifas**, **Dónde
  estamos** y **Quiénes somos**. Son un boceto: los datos del centro y del
  equipo están en las constantes `INFO_CENTRO` y `EQUIPO`.
- Cliente: **Mi horario** (semana con sus clases, cupo del mes y próxima
  clase con botón para añadirla a Google Calendar), **Reservar**
  (calendario del mes: cada día muestra cuántas clases hay; al pulsar el día
  se eligen sus clases y se abre la ficha para reservar), **Pagos** y
  **Ajustes**.
- Entrenador: **Mis clases** (semana con las clases que imparte, plazas
  ocupadas y próxima clase; al pulsar una se ven los apuntados y se puede
  cancelar), **Proponer clase** (formulario con aviso al momento si el hueco
  no vale, cómo está la sala ese día y desplegable «Nueva actividad») e
  **Impartidas** (clases ya dadas, pasar lista y hueco para las valoraciones,
  pendientes de definir). En Ajustes › Perfil edita su ficha.
- Recepción: **Resumen** (estadísticas del mes), **Clientes** (tabla con
  buscador; alta, baja, pago y edición), **Entrenadores** (fichas; alta, baja
  y edición) y **Actividades** (lista de actividades y botón «＋ Nueva actividad» que despliega el formulario). Sus Ajustes solo tienen Apariencia.
- **Ajustes** (para todos): tema claro u oscuro, color, tamaño del texto,
  pantalla al entrar, recordatorios y foto de perfil. Son **de cada cuenta**:
  se guardan en Supabase Auth, en el `user_metadata` del usuario (con
  `auth.updateUser`), no en nuestras tablas. Sin sesión, y al cerrarla, se
  vuelve a los de fábrica. `user_metadata` lo puede
  cambiar el propio usuario, así que **nunca** se usa para permisos (para eso
  está `app_metadata`). La ficha del cliente (nombre, apellidos, teléfono,
  fecha de nacimiento) se edita en su tabla, con su política RLS.
- Estética: limpia, al estilo de macOS (letra del sistema, grises suaves,
  tarjetas redondeadas con sombra ligera, colores del sistema de Apple; azul
  por defecto). La paleta está en las variables de `:root` y los retoques en
  los bloques «ESTILO MAC» y «PROPORCIONES MAC» al final del CSS (escala de
  letra 11·12·13·15·17 px y espacios en múltiplos de 4 px).
- Idea de diseño: cada pantalla debe caber sin deslizar; si no cabe, mejor
  otra pestaña o una ventana que una página larga.
- En el ordenador (desde 1024 px de ancho) y con la sesión iniciada, el menú
  es una **barra lateral** a la izquierda, como en las apps de Mac: arriba el
  centro, las pantallas agrupadas por papel (Cliente, Entrenador, Recepción) y
  abajo Ajustes y la cuenta con «Salir». Encima de cada pantalla sale un
  saludo con la fecha y un reloj con la hora de Madrid (`barraLateral()`, `saludo()` y bloque «VISTA LATERAL»
  del CSS). Sin sesión, la web pública sigue con el menú arriba.
- En el móvil (bloque «MÓVIL CÓMODO» del CSS): las pestañas van en una barra
  flotante abajo, con icono y nombre corto (`ICONO`, `CORTO`); las ventanas
  salen desde abajo como una hoja; el horario semanal se ve como agenda por
  días («Hoy» en rojo), y las listas vacías muestran un aviso con icono
  (`vacio()`).

Valoraciones (migración 010): tabla `valoracion`
(cliente + clase, nota de 1 a 5 y comentario opcional), una por reserva. Solo se
valora una clase a la que estabas apuntado, ya terminada y como mucho 30 días
después (trigger `comprobar_valoracion`). El cliente ve y cambia las suyas; el
entrenador ve las de sus clases (la web las enseña sin nombre); recepción las
ve todas. Las medias públicas salen de `valoraciones_resumen()` (solo medias y
cuántas, por entrenador y actividad). En la web: encuesta al entrar si hay
clases sin valorar, botón «★ N clases por valorar» en Mi horario, estrellas en
la ficha de clase, en «Quiénes somos», en Impartidas (entrenador) y en
Entrenadores y Actividades (recepción).

Fotos de perfil (migración 009): en Supabase Storage, cajón privado `fotos`,
un archivo por cuenta con el nombre de su id de usuario. Solo la propia
persona la sube o la borra; la ven ella, recepción y el entrenador de una clase
a la que se ha apuntado (función `privado.puedo_ver_foto`). La web pide
enlaces temporales (1 hora) a las fotos que puede ver. Salen en la cabecera,
en las fichas de clase y al pasar lista (entrenador) y en Clientes y
Entrenadores (recepción).

Datos de ejemplo (inventados) en `supabase/datos_ejemplo.sql`: no es una
migración, solo añade filas.

Las contraseñas **no** se guardan en nuestras tablas: las gestiona Supabase Auth
(`auth.users`), y `cliente.usuario_id` / `entrenador.usuario_id` enlazan con ella.

Las funciones de ayuda que usan las políticas RLS (`mi_dni_cliente`,
`mi_dni_entrenador`, `es_alumno_mio`, `es_clase_mia`) están en el esquema
**`privado`**, que Supabase no publica en la API. Así nadie puede llamarlas
directamente desde fuera.

## Reglas para trabajar en este repositorio

1. **Explicar cada cambio pensando en principiantes.** Somos estudiantes:
   cada cambio debe ir acompañado de una explicación sencilla de qué se ha
   hecho y por qué, sin dar por sabido el vocabulario técnico.
2. **No cambiar tablas sin aprobación.** Cualquier cambio en la estructura de
   la base de datos (crear, borrar o modificar tablas, columnas, claves,
   políticas…) hay que proponerlo primero y esperar a que el grupo lo apruebe.
   Tampoco se aplica nada en Supabase sin nuestra aprobación explícita.
   Los cambios se hacen siempre con una **nueva** migración numerada; no se
   editan migraciones que ya se hayan aplicado.
3. **No usar nunca la secret key de Supabase** (ni la antigua `service_role`).
   En el código de la web solo se usa la **publishable key** (antigua `anon`),
   que es pública por diseño; la seguridad la dan las políticas RLS.
   Nunca se escribe ninguna clave secreta en el repositorio.
