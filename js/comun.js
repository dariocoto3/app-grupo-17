// ===========================================================================
// comun.js — código que comparten TODAS las páginas.
// Cada página lo carga con <script src="js/comun.js"></script>, después de
// cargar supabase-js desde el CDN.
// ===========================================================================


// ---------------------------------------------------------------------------
// 1. Conexión con Supabase
//    La URL y la publishable key son PÚBLICAS por diseño: lo que protege los
//    datos son las políticas RLS. (La secret key no se usa nunca.)
//    Se llama "clienteSupabase" porque la librería ya ocupa el nombre
//    "supabase" (window.supabase); repetirlo rompería la página.
// ---------------------------------------------------------------------------
const SUPABASE_URL = 'https://abrhjlgknclqcvfoqjxr.supabase.co';
const SUPABASE_KEY = 'sb_publishable_91gJTboRo8mgOd6RtNX6XA_cmBEuHwV';
const clienteSupabase = window.supabase.createClient(SUPABASE_URL, SUPABASE_KEY);

// Regla del negocio (la base de datos también la comprueba).
const LIMITE_CLASES_MES = 8;


// ---------------------------------------------------------------------------
// 2. Ayudas para manejar la página
// ---------------------------------------------------------------------------

// Busca un elemento por su id.
const $ = (id) => document.getElementById(id);

// Muestra un mensaje en verde ('ok'), rojo ('error') o naranja ('aviso').
function mostrarMensaje(elemento, texto, tipo = '') {
  elemento.textContent = texto;
  elemento.className = 'mensaje ' + tipo;
}

// Añade una celda <td> a una fila. Si es texto se usa textContent, que nunca
// se interpreta como HTML (así nadie puede "colar" código en la página).
function crearCelda(fila, contenido, clase = '') {
  const celda = document.createElement('td');
  if (contenido instanceof Node) celda.appendChild(contenido);
  else celda.textContent = contenido ?? '';
  if (clase) celda.className = clase;
  fila.appendChild(celda);
  return celda;
}

// Crea un botón que ejecuta "alPulsar" cuando se hace clic.
function crearBoton(texto, alPulsar, clase = 'secundario') {
  const boton = document.createElement('button');
  boton.type = 'button';
  boton.textContent = texto;
  boton.className = clase;
  boton.addEventListener('click', alPulsar);
  return boton;
}

// Crea una etiqueta de color (por ejemplo, "Reservada" o "Cancelada").
function crearEtiqueta(texto, tipo = '') {
  const span = document.createElement('span');
  span.className = 'etiqueta ' + tipo;
  span.textContent = texto;
  return span;
}


// ---------------------------------------------------------------------------
// 3. Fechas y horas
//    La base de datos guarda las fechas como '2026-12-24' y las horas como
//    '10:00:00'. Estas funciones las convierten a un formato más legible.
// ---------------------------------------------------------------------------

// Fecha de hoy en formato 'AAAA-MM-DD' (según la hora del ordenador).
function hoyISO() {
  const ahora = new Date();
  ahora.setMinutes(ahora.getMinutes() - ahora.getTimezoneOffset());
  return ahora.toISOString().slice(0, 10);
}

// '2026-12-24' -> 'jue, 24 dic 2026'
function formatearFecha(fechaISO) {
  // Se añade la hora 00:00 para que el navegador no la mueva de día.
  return new Date(fechaISO + 'T00:00:00').toLocaleDateString('es-ES', {
    weekday: 'short', day: 'numeric', month: 'short', year: 'numeric',
  });
}

// '10:00:00' -> '10:00'
function formatearHora(hora) {
  return hora ? hora.slice(0, 5) : '';
}

// '2026-12-24' -> '2026-12' (sirve para agrupar por mes)
function claveMes(fechaISO) {
  return fechaISO.slice(0, 7);
}

// '2026-12' -> 'diciembre de 2026'
function nombreMes(clave) {
  const [anio, mes] = clave.split('-').map(Number);
  return new Date(anio, mes - 1, 1).toLocaleDateString('es-ES', { month: 'long', year: 'numeric' });
}

// 42.5 -> '42,50 €'
function formatearEuros(importe) {
  return Number(importe).toLocaleString('es-ES', { style: 'currency', currency: 'EUR' });
}


// ---------------------------------------------------------------------------
// 4. Errores en lenguaje sencillo
//    Supabase devuelve errores técnicos (con un "código"). Aquí se traducen.
// ---------------------------------------------------------------------------
function traducirError(error) {
  const mensaje = error?.message ?? String(error);
  const codigo = error?.code;

  // Errores de inicio de sesión / registro (Supabase Auth)
  if (codigo === 'invalid_credentials' || mensaje.includes('Invalid login credentials'))
    return 'Email o contraseña incorrectos.';
  if (codigo === 'email_not_confirmed')
    return 'Todavía no has confirmado tu email. Revisa tu correo.';
  if (codigo === 'user_already_exists' || mensaje.includes('already registered'))
    return 'Ya existe una cuenta con ese email.';
  if (codigo === 'weak_password')
    return 'La contraseña es demasiado débil (mínimo 6 caracteres).';

  // Errores de la base de datos (códigos de PostgreSQL)
  if (codigo === '42501') return 'No tienes permiso para hacer esto.';
  if (codigo === '23505') {
    if (mensaje.includes('actividad_nombre_key')) return 'Ya existe una actividad con ese nombre.';
    if (mensaje.includes('cliente_pkey')) return 'Ya hay un cliente registrado con ese DNI.';
    if (mensaje.includes('email_key')) return 'Ese email ya está en uso.';
    if (mensaje.includes('usuario_id_key')) return 'Tu cuenta ya tiene una ficha creada.';
    return 'Ese dato ya existe.';
  }
  if (codigo === '23503') return 'No se puede: hay otros datos que dependen de este.';
  if (codigo === '23514') {
    if (mensaje.includes('clase_check')) return 'La hora de fin debe ser posterior a la de inicio.';
    return 'Algún dato no es válido.';
  }
  // P0001 = mensajes de nuestros triggers (ya están en español).
  if (codigo === 'P0001') return mensaje;

  return mensaje;
}


// ---------------------------------------------------------------------------
// 5. ¿Quién ha iniciado sesión?
//    Devuelve { sesion, rol, ficha }:
//      - rol = 'entrenador', 'cliente' o null (sesión iniciada pero sin ficha)
//      - ficha = su fila de la tabla entrenador o cliente
// ---------------------------------------------------------------------------
async function obtenerUsuario() {
  const { data: { session } } = await clienteSupabase.auth.getSession();
  if (!session) return { sesion: null, rol: null, ficha: null };

  const uid = session.user.id;

  // ¿Es un entrenador? (Las fichas de entrenador las crea el administrador.)
  const entrenadores = await clienteSupabase.from('entrenador').select('*').eq('usuario_id', uid);
  if (entrenadores.data?.length) return { sesion: session, rol: 'entrenador', ficha: entrenadores.data[0] };

  // ¿Es un cliente? (La RLS solo le deja ver su propia ficha.)
  const clientes = await clienteSupabase.from('cliente').select('*').eq('usuario_id', uid);
  if (clientes.data?.length) return { sesion: session, rol: 'cliente', ficha: clientes.data[0] };

  return { sesion: session, rol: null, ficha: null };
}


// ---------------------------------------------------------------------------
// 6. Menú de navegación
//    Cada página tiene <nav id="menu"></nav> y <body data-pagina="...">.
//    El menú cambia según quién haya iniciado sesión.
// ---------------------------------------------------------------------------
const ENLACES = {
  publico:    [['index.html', 'Inicio', 'inicio'], ['acceso.html', 'Acceder', 'acceso']],
  sinFicha:   [['index.html', 'Inicio', 'inicio'], ['perfil.html', 'Mi perfil', 'perfil']],
  cliente:    [['index.html', 'Inicio', 'inicio'], ['clases.html', 'Clases', 'clases'],
               ['mis-reservas.html', 'Mis reservas', 'mis-reservas'], ['mis-pagos.html', 'Mis pagos', 'mis-pagos'],
               ['perfil.html', 'Mi perfil', 'perfil']],
  entrenador: [['index.html', 'Inicio', 'inicio'], ['mis-clases.html', 'Mis clases', 'mis-clases'],
               ['actividades.html', 'Actividades', 'actividades'], ['perfil.html', 'Mi perfil', 'perfil']],
};

function pintarMenu(usuario) {
  const menu = $('menu');
  if (!menu) return;
  menu.innerHTML = '';

  const marca = document.createElement('span');
  marca.className = 'marca';
  marca.textContent = 'Centro de entrenamiento';
  menu.appendChild(marca);

  let tipo = 'publico';
  if (usuario.sesion) tipo = usuario.rol ?? 'sinFicha';

  const paginaActual = document.body.dataset.pagina;
  for (const [href, texto, clave] of ENLACES[tipo]) {
    const enlace = document.createElement('a');
    enlace.href = href;
    enlace.textContent = texto;
    if (clave === paginaActual) enlace.className = 'activa';
    menu.appendChild(enlace);
  }

  if (usuario.sesion) {
    menu.appendChild(crearBoton('Cerrar sesión', cerrarSesion));
  }
}

async function cerrarSesion() {
  await clienteSupabase.auth.signOut();
  location.href = 'index.html';
}


// ---------------------------------------------------------------------------
// 7. Preparar la página
//    Pinta el menú y comprueba que quien entra puede ver esta página.
//    rolNecesario:
//      null         -> página pública
//      'sesion'     -> basta con haber iniciado sesión (perfil)
//      'cliente'    -> solo clientes
//      'entrenador' -> solo entrenadores
//    Devuelve el usuario, o null si le hemos mandado a otra página.
//
//    OJO: esto solo decide qué se ENSEÑA. La seguridad de verdad la ponen
//    las políticas RLS de la base de datos.
// ---------------------------------------------------------------------------
async function prepararPagina(rolNecesario) {
  const usuario = await obtenerUsuario();
  pintarMenu(usuario);

  if (!rolNecesario) return usuario;

  if (!usuario.sesion) {                     // sin sesión -> a iniciar sesión
    location.href = 'acceso.html';
    return null;
  }
  if (rolNecesario === 'sesion') return usuario;

  if (!usuario.rol) {                        // sesión pero sin ficha -> a completarla
    location.href = 'perfil.html';
    return null;
  }
  if (usuario.rol !== rolNecesario) {        // rol equivocado -> aviso
    const contenido = $('contenido');
    contenido.innerHTML = '';
    const aviso = document.createElement('section');
    aviso.textContent = rolNecesario === 'entrenador'
      ? 'Esta página es solo para entrenadores.'
      : 'Esta página es solo para clientes.';
    contenido.appendChild(aviso);
    return null;
  }
  return usuario;
}

// Página a la que va cada tipo de usuario después de iniciar sesión.
function paginaDeInicio(usuario) {
  if (usuario.rol === 'entrenador') return 'mis-clases.html';
  if (usuario.rol === 'cliente') return 'clases.html';
  return 'perfil.html';
}
