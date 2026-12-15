# CHANGELOG

## [Sin publicar] — rama `audit/optimizacion-y-rediseno` (2026-12-14)

### Enviar a Marea TV
- Nuevo botón «Enviar a la TV» en la ficha de película y en cada episodio (iPhone y Android). La tele (app Marea para LG webOS o Samsung Tizen) reproduce desde Usenet con su propia cuenta, en calidad original; el móvil hace de mando (pausa, ±10/30 s, barra, detener) y guarda el punto en «Seguir viendo».
- Emparejado con código de 6 cifras en pantalla, órdenes firmadas, sin credenciales en tránsito. Descubrimiento por la red local sin multicast, con entrada manual de IP.
- Texto del permiso de red local de iOS actualizado para mencionar Marea TV.
- «Copiar biblioteca a la tele» (Gestionar biblioteca): pasa todos los NZB del teléfono a Marea TV en lotes firmados para verlos allí sin el móvil ni indexador. La tele descarta los que ya tiene; el móvil recuerda lo enviado y la siguiente vez solo manda lo nuevo. Se puede detener y reanudar; la biblioteca de la tele se actualiza sola.

### Diseño e identidad (propuesta E, nombre Marea)
- Filtros rápidos en Catálogo y Mi lista: Todas · 4K · 1080p · HDR · Géneros · Año (por décadas). La calidad se aplica solo a películas; el contador muestra «X de Y» con filtros activos.
- Fase 2: pestaña Inicio «Tu corriente de hoy», dock con botón central, ficha a sangre con hoja de calidades, paleta Marea en el reproductor y transiciones de 240 ms.
- Nuevo sistema de diseño `lib/theme/marea_theme.dart` (oscuro por defecto y claro) aplicado a toda la app vía `ThemeData`.
- Carátulas con esquina «gota», logotipo vectorial en catálogo, arranque e inicio; divisor de onda.
- Nombre visible «Marea» en iOS, macOS, Android y en la app; iconos regenerados. Identificadores y datos sin cambios.
- Arnés de capturas (`test/screenshots_test.dart`) usa el tema Marea; nuevo `test/marea_screenshots_test.dart` (opcional).
- Trabajo en segundo plano: corregido fallo silencioso con bibliotecas >2 000 títulos (`lib/storage/off_thread.dart`).

### Corregido
- LG webOS: la app no conservaba nada guardado en el almacenamiento seguro (cuenta de Usenet, claves, emparejado con el móvil) porque faltaba el permiso `securitykey.operation` en `webos/meta/appinfo.json`; el plugin de LG devolvía vacío sin avisar. Detectado en una LG OLED48C4 real: el emparejado se completaba y la siguiente orden ya se rechazaba.
- «Copiar biblioteca a la tele» distingue ahora el reloj desfasado de un emparejado perdido.
- «Seguir viendo» guarda los fotogramas a 640 px en vez de a resolución completa (de 1–3 MB a decenas de KB).
- Abrir la biblioteca con muchos títulos es ≈2× más rápido (escaneo en lotes paralelos).
- Elegir un NZB sin extensión ya no carga el archivo entero en memoria para comprobarlo.
- Las entradas de «Seguir viendo» abiertas desde el historial reconocen si el NZB es de la biblioteca propia.
- Rutas guardadas (historial, episodios vistos, favoritos, papelera, fotogramas) siguen funcionando cuando iOS mueve el contenedor de la app al actualizar (`lib/storage/container_paths.dart`).
- Los «no encontrado» de TMDB vuelven a cachearse 1 día (regresión reciente que repetía consultas en cada apertura).
- Una sola instancia de `MetadataService` y `LocalLibraryStore`: evita que varias copias sobrescriban la caché de metadatos.
- La recarga de la biblioteca ya no se pierde si llega mientras otra está en curso.
- `favorites.json` dañado se conserva para recuperación en vez de sobrescribirse.
- Al quitar un elemento de «Seguir viendo» se borra su fotograma.
- Cerrar el reproductor espera como máximo 0,9 s a la captura del fotograma.
- Tests de historial y biblioteca actualizados al nuevo diseño (fallaban en la versión inicial).
- `flutter analyze`: de 15 avisos a 0.

### Rendimiento
- Instantánea persistente del catálogo: la biblioteca se muestra al instante y se actualiza en segundo plano.
- Filtro/orden del catálogo memorizados y normalización de títulos cacheada.
- Huella de NZB y JSON grandes procesados en isolates.
- Caché de lectura podada; comprobación de NZB completos cacheada.
- Caché de metadatos: hasta 60 000 entradas, escritura atómica en isolate.

### Añadido
- `backdropPath` en metadatos y jerarquía de imagen en «Seguir viendo»: fotograma → fondo oficial → carátula → marcador.
- Benchmarks sintéticos opcionales (`test/perf/`, `ZANZIBARR_BENCH=1`).
- Prototipo navegable con cinco propuestas de diseño, 15 pantallas cada una, comparador y capturas (`design_previews/`).
- Seis propuestas de nombre y logotipo (`design_previews/branding/`).
- Informes: AUDIT_REPORT, PERFORMANCE_REPORT, TEST_REPORT, DESIGN_PROPOSALS, ARCHITECTURE, INSTALLATION.

### Sin cambios deliberados
- Bundle ID, firma, almacenamiento seguro, workflow `ios-fixed-build.yml`, motor Rust.
