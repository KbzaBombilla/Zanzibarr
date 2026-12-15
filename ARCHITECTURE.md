# ARCHITECTURE — Biblioteca local, cachés e historial

Complementa `AGENTS.md` §2 (motor Rust, NNTP, servidor HTTP local, libmpv). Este documento cubre la capa Flutter tocada en esta rama.

## Flujo de apertura del catálogo (iOS, `catalogHome`)

```
main()  ── await ContainerPaths.initialize()   (rutas del contenedor actual, ~ms)
  │
HomeScreen (iOS) ─▶ LocalLibraryScreen(catalogHome)
  │  1. loadSnapshot()  ── catalog_snapshot_v1.json ─▶ pinta el último catálogo válido
  │  2. syncSignature() + scan()  (en segundo plano, barra fina)
  │        ├─ read_cache_v4.json: item/huella/«completo» por sello (tamaño+fechas)
  │        ├─ huella de segmentos en Isolate.run (>64 KB)
  │        └─ guarda nueva instantánea + poda caché
  │  3. _indexMetadata(): 3 trabajadores ─▶ MetadataService.shared
  │        └─ tmdb_cache_v2.json (positivos 30 d, negativos 1 d, ≤60 000)
  └─ vista derivada memorizada (filtro/orden) ─▶ GridView.builder (virtualizado)
```

## Almacenamiento persistente (todo en el contenedor de la app)

| Dato | Ubicación | Formato | Escritura |
|---|---|---|---|
| NZB importados + `.manifest.json` | Application Support/`nzb_library/` | archivos | copia/rename |
| Carpeta sincronizada | Documents/`NZB/` (visible en Archivos) | archivos del usuario, **solo lectura** | nunca |
| Instantánea del catálogo | `nzb_library/catalog_snapshot_v1.json` | JSON v1 | atómica |
| Caché de lectura | `nzb_library/read_cache_v4.json` | JSON por ruta | atómica |
| Favoritos | `nzb_library/favorites.json` | lista de claves | atómica |
| Carpetas externas | `nzb_library/folders.json` | lista | atómica |
| Papelera de limpieza | `nzb_library/cleanup_trash/copy-*/record.json` | JSON + archivos | — |
| Metadatos TMDB/OMDb | Application Support/`metadata/tmdb_cache_v2.json` | JSON | atómica |
| Fotogramas «Seguir viendo» | Application Support/`resume_thumbnails_v1/*.jpg` | JPEG, máx. 60 | atómica |
| Historial / episodios vistos | Llavero (`flutter_secure_storage`) | JSON | — |
| Credenciales y claves API | Llavero | — | — |

## Rutas tras actualizar la app (iOS)

iOS puede cambiar el UUID del contenedor de datos al actualizar o reinstalar encima. `ContainerPaths` detecta rutas guardadas bajo `/Library/Application Support/…` o `/Documents/…` de otro contenedor y las reescribe al actual **solo si el archivo existe allí**. Se aplica al leer historial, episodios vistos, favoritos, registros de papelera e `itemAtPath`. Las miniaturas usan una clave independiente del contenedor y leen también la clave antigua.

## ¿SQLite / Drift?

Evaluado y **no introducido** por ahora:

- Las lecturas son «todo el catálogo» (rejilla, orden, búsqueda en memoria); una instantánea JSON decodificada en isolate cubre el arranque instantáneo sin dependencia nativa nueva (importante en iOS sin firma y en TV).
- El coste dominante medido es el escaneo del sistema de archivos (stat por archivo), que una base de datos no elimina; lo elimina un escaneo incremental (pendiente, AUDIT M9).
- Reconsiderar Drift/SQLite si: (a) la caché de metadatos supera ~30 MB y su carga en isolate se nota, (b) se añaden consultas con filtros combinados persistentes, o (c) se necesita historial/estadísticas con miles de eventos. La migración sería por versión de archivo (`*_v1.json` → tabla), sin tocar los NZB.

## Enviar a Marea TV (`lib/remote/`)

```
iPhone (main.dart)                         TV (tv_main.dart, Tizen/webOS)
 send_to_tv.dart ── descubre ─────────────▶ remote_receiver.dart (HTTP :47820)
   barrido /24 por HTTP GET /hello            │
 remote_client.dart ── empareja ──────────▶  código de 6 cifras en pantalla
   clave derivada (código + 2 nonces)        (tv_remote_host.dart)
 ── POST /play (NZB + manifiesto + minuto) ▶ importa a su biblioteca → abre el reproductor
 ── /control, /status (firmados HMAC) ─────▶ remote_playback_hub.dart ⇄ TvPlayerScreen
 library_sync.dart ── POST /library/import ▶ importa por lotes (≤64 títulos / 8 MB)
   registro de lo ya enviado por tele          y avisa a la biblioteca abierta
```

- Descubrimiento sin multicast (en iOS el multicast exige un permiso especial de Apple): se pregunta a las 254 direcciones de la red local en paralelo, 700 ms cada una.
- Seguridad: el código y la clave nunca viajan; las órdenes llevan HMAC-SHA256 con marca de tiempo (±120 s) y se rechazan repeticiones. Quien capture el emparejado en la misma red podría probar el millón de códigos sin conexión, así que conviene emparejar en la red de casa. Las credenciales de Usenet no salen de cada aparato.
- La tele guarda los móviles emparejados y el móvil las teles en el almacenamiento seguro (llavero / CKMC).
- Al cerrar el mando, el móvil guarda la posición en su «Seguir viendo».
- Copiar biblioteca: el móvil manda los NZB (y sus manifiestos) en lotes; la tele los importa uno detrás de otro (sin pisarse con /play) con la deduplicación habitual, y separa en rondas los títulos con el mismo nombre de archivo. El móvil guarda en `remote/library_sent_<tele>.json` (solo rutas, tamaños y fechas) qué ha enviado; se borra al olvidar la tele.
- Pendiente: receptor en Android TV (usa `main.dart` y el reproductor media_kit, aún no conectado al hub) y lista de móviles emparejados en los Ajustes de la tele (hoy se olvida desde el móvil).

## Concurrencia

- Un único `MetadataService.shared` (semáforo de 3 peticiones, deduplicación de peticiones en vuelo) y un único `LocalLibraryStore.shared`.
- Mutaciones del historial serializadas (`_serializedHistoryMutation`).
- Recargas del catálogo serializadas con cola de un elemento (`_reloadPending`).
- Trabajo CPU pesado fuera del isolate de UI: JSON grande (>256 KB) y XML de NZB (>64 KB).
