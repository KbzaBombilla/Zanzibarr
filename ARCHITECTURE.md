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

## Concurrencia

- Un único `MetadataService.shared` (semáforo de 3 peticiones, deduplicación de peticiones en vuelo) y un único `LocalLibraryStore.shared`.
- Mutaciones del historial serializadas (`_serializedHistoryMutation`).
- Recargas del catálogo serializadas con cola de un elemento (`_reloadPending`).
- Trabajo CPU pesado fuera del isolate de UI: JSON grande (>256 KB) y XML de NZB (>64 KB).
