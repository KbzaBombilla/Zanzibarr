# AUDIT_REPORT — Auditoría técnica (2026-12-14)

Rama: `audit/optimizacion-y-rediseno` · Referencia inicial: tag `baseline/pre-audit-2026-12-14` (= `70f22e7`).

Alcance revisado en profundidad: `lib/library/*`, `lib/metadata/metadata_service.dart`, `lib/player/playback_history.dart`, cambios recientes de `lib/player/player_screen.dart`, `lib/app_shell.dart`, `lib/main.dart`, `lib/player/player_launcher.dart`, `pubspec.yaml`, `.github/workflows/ios-fixed-build.yml`, y la batería de tests. El motor Rust (`rust/`) no se ha modificado ni auditado línea a línea (ver «Pendiente»).

Estados: **Corregido** (cambio de código + verificación automática), **Corregido sin verificar en dispositivo**, **Pendiente**, **No es un fallo**.

## Críticos

| # | Archivo / localización | Causa | Consecuencia | Solución | Pruebas | Estado |
|---|---|---|---|---|---|---|
| C1 | `playback_history.dart`, `local_library.dart` (favoritos, papelera, `itemAtPath`), miniaturas | Se guardan **rutas absolutas** del contenedor iOS. iOS puede mover el contenedor (`…/Application/<UUID>/`) al actualizar o reinstalar encima (Sideloadly). | Tras actualizar: «Seguir viendo» apunta a archivos inexistentes, miniaturas huérfanas, favoritos por ruta perdidos, la papelera no se puede restaurar (`original.parent != library`). | Nuevo `lib/storage/container_paths.dart`: reubica rutas de un contenedor anterior al actual solo si el original falta y el reubicado existe. Aplicado al cargar historial, episodios vistos, favoritos, registros de papelera, `itemAtPath`; las miniaturas usan una clave estable independiente del contenedor (con lectura de la clave antigua). Inicialización síncrona en `main()`. | `test/container_paths_test.dart` (tests de reubicación e historial) | Corregido · **pendiente de verificar en iPhone real** |
| C2 | `metadata_service.dart` (`_remember`, `_loadCache`) | Cambio reciente: los «no encontrado» dejaron de cachearse. | Cada apertura del catálogo vuelve a consultar TMDB por todos los títulos sin coincidencia → lentitud, consumo de cuota. Rompía `metadata_service_test` («ıska önbelleklenir»). | Caché negativa restaurada (TTL 1 día, ya definido en `_CacheEntry`). Los errores de red/429/401 siguen sin cachearse. | `metadata_service_test.dart` vuelve a pasar | Corregido |
| C3 | `app_shell.dart` `_HistoryCard`, `search_screen.dart`, `local_library_screen.dart` | Cada tarjeta del historial creaba su propio `MetadataService` y `LocalLibraryStore`. | N cargas completas de la caché de disco; varias instancias escribían el **mismo** `tmdb_cache_v2.json` con su propia copia en memoria → pérdida de caché por sobrescritura. | `MetadataService.shared` y `LocalLibraryStore.shared`; las pantallas no desechan la instancia compartida. | Suite completa | Corregido |

## Altos

| # | Archivo / localización | Causa | Consecuencia | Solución | Pruebas | Estado |
|---|---|---|---|---|---|---|
| A1 | `local_library_screen.dart` `_reload`/`build` | Sin caché de catálogo: `_loading` es true mientras el catálogo está vacío. | Pantalla de carga completa en cada arranque (≈9 s con 30 000 títulos sintéticos, ver PERFORMANCE_REPORT). | Instantánea persistente `catalog_snapshot_v1.json` (escritura atómica, decodificación en isolate si es grande). Se muestra al instante y el escaneo actualiza en segundo plano con una barra fina. | `container_paths_test.dart` (instantánea / instantánea corrupta), benchmark | Corregido |
| A2 | `local_library_screen.dart` `_buildBody`, `_movieGroups` | Filtrado + ordenación de todo el catálogo en **cada** `build`; `_normalizeTitle` (15 `replaceAll` + regex) dentro del comparador; `_movieGroups()` llamado 3 veces por build; repintado cada 200 ms durante la indexación. | Tirones de UI proporcionales a n·log n en bibliotecas grandes. | Vista derivada memorizada por (items, versión de metadatos, búsqueda, orden, pestaña, favoritos); grupos memorizados; normalización cacheada; tic de refresco adaptativo (1,2 s con >3 000 títulos). | Tests de pantalla | Corregido (medición de UI en dispositivo pendiente) |
| A3 | `local_library_screen.dart` `_reload` | `if (_refreshing) return;` descarta la petición. | Tras volver de Ajustes, importar o limpiar durante un escaneo, la biblioteca no se actualiza. | Recarga encolada (`_reloadPending`). | Tests de pantalla | Corregido |
| A4 | `local_library.dart` `_nzbFingerprint` | `XmlDocument.parse` de NZB completos en el isolate de UI. | Bloqueos de cientos de ms con packs de temporada de varios MB (importación, deduplicación). | Función pura `nzbSegmentFingerprint` ejecutada con `Isolate.run` a partir de 64 KB. | 3 tests nuevos | Corregido |
| A5 | `metadata_service.dart` | Límite de 5 000 entradas; persistencia no atómica en el hilo de UI. | Con >5 000 títulos la caché se recicla y se vuelve a pedir todo en cada arranque; un cierre durante la escritura corrompe toda la caché. | Límite 60 000, codificación/decodificación en isolate, escritura temp + rename. | Suite | Corregido |
| A6 | `test/home_history_test.dart`, `test/local_library_screen_test.dart` | Tests desactualizados tras el rediseño (contenido fuera de pantalla, título técnico esperado). | Fallaban ya en la versión inicial. | Superficie de test alta / título limpio esperado («Ornek Film», nunca «Ornek.Film.2024»). No se ha desactivado ninguna aserción. | Pasan | Corregido |
| A7 | `local_library.dart`, `metadata_service.dart` (trabajo en segundo plano introducido en esta auditoría) | Detectado por el benchmark: `Isolate.run` con cierres dentro de métodos de instancia capturaba `this` (con `Timer`, `http.Client`… no transferibles). El error se tragaba y no se escribía la caché de lectura ni la instantánea en bibliotecas >2 000 títulos. | Relanzar con 5 000+ títulos costaba lo mismo que un escaneo en frío; la instantánea no aparecía. | `lib/storage/off_thread.dart`: funciones de nivel superior (`jsonDecodeOffThread`, `jsonEncodeOffThread`, `runOffThread`) que solo capturan datos. | `test/large_library_isolate_test.dart` (2 100 títulos / NZB >64 KB) | Corregido |

## Medios

| # | Archivo | Problema | Solución | Estado |
|---|---|---|---|---|
| M1 | `local_library.dart` `_flushReadCache` | `read_cache_v4.json` crece sin límite con archivos renombrados/borrados. | Poda de entradas no vistas en el escaneo. Test incluido. | Corregido |
| M2 | `local_library.dart` `_completeNzb` / `syncSignature` | Cada sondeo de 30 s abre y lee la cola de **todos** los NZB de la carpeta sincronizada. | Se cachea «completo» por sello (tamaño + fechas). | Corregido |
| M3 | `local_library.dart` `loadFavorites` | JSON corrupto lanzaba excepción; el siguiente guardado lo sobrescribía vacío. | Se conserva copia `favorites.json.corrupt-<ts>` y se devuelve vacío. Test incluido. | Corregido |
| M4 | `local_library.dart` `_saveFolders`, `saveFavorites` | Escritura no atómica / nombre temporal fijo. | temp único + rename. | Corregido |
| M5 | `app_shell.dart` `_removeHistoryEntry` | Al quitar del historial el fotograma quedaba en disco. | `PlaybackThumbnailStore.delete`. | Corregido |
| M6 | `player_screen.dart` `_closePlayer` | Cerrar esperaba hasta 2 s a la captura. | 0,9 s al cerrar. | Corregido sin verificar en dispositivo |
| M7 | `player_screen.dart` `_captureResumeFrame` | Fotograma JPEG a resolución completa (4K ≈ 1–3 MB). Límite de 60 archivos acota el disco, pero no la memoria/tiempo de codificación. | Reescalar a ~640 px (requiere decodificar/codificar fuera de UI). | **Corregido**: `shrinkThumbnail` reduce a 640 px en segundo plano (paquete `image`, MIT). |
| M8 | `app_shell.dart` `_HistoryCard` | Jerarquía de imagen incompleta (fotograma → carátula). | Fotograma → fondo oficial (nuevo `backdropPath`) → carátula → marcador. Imagen oficial de episodio aún no. | Parcial · episodio **pendiente** |
| M9 | `local_library.dart` `scan` | Cada recarga hace 2–3 `stat` por archivo (9 s con 30 000). | Mitigado por la instantánea (ya no bloquea la UI). Escaneo incremental por mtime de carpeta. | **Corregido**: consultas en lotes paralelos y existencia del manifiesto desde el listado; relanzar con 30 000 títulos ≈2× más rápido. |

## Bajos

| # | Archivo | Problema | Estado |
|---|---|---|---|
| B1 | `app_shell.dart` `_looksLikeNzb` | Lee el archivo completo para mirar 64 KB de cabecera. | **Corregido**: lee solo los primeros 64 KB. |
| B2 | `local_library.dart` `itemAtPath` | Devuelve siempre `imported: false`. Solo afecta a la tarjeta del historial. | **Corregido**: `imported` es cierto si el archivo está en la biblioteca propia. |
| B3 | Analizador | 15 avisos `info` en la versión inicial (llaves, `__`, import innecesario, campo no final). | Corregido: `flutter analyze` sin incidencias |
| B4 | `.github/workflows/ios-fixed-build.yml` | `runs-on: macos-26-intel` compila `aarch64-apple-ios` (compilación cruzada válida). Sin cambios. | No es un fallo |

## Fallos de test del entorno (no del código)

En Windows fallan 8 tests también en la versión inicial: `android_signing_test` (3) y `tv_platform_config_test` (3) por finales de línea CRLF (`core.autocrlf=true`) y ausencia de `bash`; `rust_bridge_test` (requiere la biblioteca nativa compilada); `screenshots_test` (requiere fuentes de macOS). Deben pasar en el runner macOS/Linux de CI; no se han modificado.

## Seguridad y privacidad

- No se han añadido credenciales. Los registros nuevos no contienen rutas ni claves.
- Las miniaturas siguen en Application Support (no en el llavero ni en Documentos visibles en Archivos).
- La reubicación de rutas nunca mueve ni borra archivos: solo reescribe cadenas cuando el destino existe.
- No se han cambiado bundle ID, App Group, keychain ni firma.

## Pendiente / bloqueado

- Verificación en iPhone real (actualización encima de una versión anterior con datos). **Bloqueado**: requiere el dispositivo y Sideloadly del usuario.
- Compilación iOS: **bloqueado en este equipo** (Windows). Se valida con el workflow `iOS build (Fixed)`.
- Motor Rust no modificado. `cargo test` ejecutado: 350 pasan, 0 fallan. `cargo clippy` **no ejecutado**.
- Rediseño completo de la app (Fase 7): a la espera de la elección de propuesta.
