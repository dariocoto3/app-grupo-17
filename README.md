# app-grupo-17

Aplicación web para un **centro de entrenamiento**: los clientes pagan cada
mes una suscripción (básica, 4 clases; estándar, 8; premium, 12), los
entrenadores proponen clases de distintas actividades y los clientes se
apuntan a ellas.

## Enlaces

- **App publicada:** <https://app-grupo-17.pages.dev>
- **Repositorio:** <https://github.com/dariocoto3/app-grupo-17>
- **Modelo entidad-relación:** [`docs/modelo-er.png`](docs/modelo-er.png)

## Miembros del grupo 17

- Darío
- Nico
- Gonzalo

## Tecnología

- Página estática (HTML + CSS + JavaScript, sin compilación): `index.html`.
- **Supabase** como base de datos y autenticación. Las migraciones SQL están
  en [`supabase/migraciones/`](supabase/migraciones/).
- **Cloudflare Pages** publica la web cada vez que se fusiona un cambio en `main`.

Más detalles del modelo de datos y de las reglas de trabajo en
[`CLAUDE.md`](CLAUDE.md).
