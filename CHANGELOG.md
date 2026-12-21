# CHANGELOG

## [Sin publicar] — rama `dev/desktop-ba` (2026-12-21)
- Windows/macOS/Linux abren el mismo inicio que el iPhone: catálogo de la Biblioteca Cloud, «Para esta noche», «Sigue la corriente», sagas, novedades y Mi lista. Sin «Abrir NZB» ni tarjetas de indexador/TMDB en el inicio.
- Diseño «D2 Cartelera»: pestañas arriba (Inicio · Películas · Series · Sagas · Mi lista · Seguir viendo, atajos Ctrl/⌘+1…6 y Ctrl/⌘+, para Ajustes) sobre una portada a todo el ancho con el fondo de TMDB, título, año, géneros, duración, sinopsis, «Ver ahora», «Mi lista» y «Ficha», con flechas y puntos. Sin clave TMDB se ve la marea de Marea. La ventana sigue siendo normal (no pantalla completa).
- En el iPhone el inicio no cambia (en ventanas anchas su carrusel muestra una fila de carteles).
- Interruptor «Inicio de escritorio» en Ajustes (solo escritorio) para volver al inicio anterior.
- «Configurar con el móvil» en Windows/Mac: el ordenador muestra un código de 6 dígitos y, al escribirlo en el iPhone (Ajustes → «Configurar ordenador»), recibe cifrados la cuenta Usenet activa, el acceso de lectura a la Biblioteca Cloud, las claves de metadatos y queda vinculada la cuenta Marea. Sin correo ni contraseña. Misma Wi-Fi; si el iPhone no lo encuentra, se puede escribir la IP que muestra el ordenador. El correo y la contraseña siguen disponibles.

## [Sin publicar] — rama `dev/sagas-smart-intro` (2026-12-20)
- Sagas con progreso: indicador de marea (lo visto de lo disponible y, en el aro, de la saga entera), línea de etapas por película, «Continuar · título» y cuánto tiempo queda. Se ven también las películas de la saga que no tienes, sin botón de reproducir y sin descargar nada.
- El progreso de las películas va por película, no por archivo: lo empezado en 1080p sigue en 4K si es el mismo montaje. «Marcar como vista / pendiente» desde la saga.
- «Saltar intro» solo aparece cuando es fiable para ese capítulo (tu marca en ese capítulo, o el capítulo «Intro» del archivo coincidiendo con la marca de la temporada). Nunca salta solo y «Deshacer» devuelve al punto anterior durante 6 s. Las marcas nuevas se guardan por capítulo.
- Nuevo aspecto: botón de intro con borde coral→laguna, cuenta atrás dentro de «Siguiente capítulo» y «Estás viendo» con la serie en grande y el distintivo «T1 E3». La cuenta atrás ya sale en castellano.
- Dos interruptores en Ajustes → Reproducción para desactivar cada novedad y volver a lo anterior.

## [Sin publicar] — rama `visual/marea-calidad-pastillas` (2026-12-18)
- Selector de calidad «Q1 Pastillas» en la ficha de película: una pastilla por calidad (4K, 1080p, 720p…) bajo «Reproducir»; un toque cambia, sin hojas ni menús. «Ver todas (N) ›» abre las tarjetas completas con todas las copias.
- Con una sola calidad no se pregunta nada: una franja «1080p · Latino · 5.1 · 4,2 GB» y, si hay varias copias, «✓ Mejor copia ›» para elegir otra.
- En la tele las pastillas llevan el halo de foco y se recorren con el mando. Los capítulos de series siguen con su selector al pulsarlos.

## [Marea 2.4.0+25] — 2026-12-17
- LG webOS: se elimina la opción de mezcla de audio no compatible y se neutraliza la petición interna de volumen predeterminado del controlador Flutter. El volumen sigue dependiendo del mando de la TV.
- Se añade una prueba de arranque del reproductor con un backend que rechaza ambas operaciones; no se modifican las rutas iOS/Tizen.

## [Marea 2.4.0+24] — 2026-12-17
- Se conserva de forma segura una conexión Cloud pendiente tras recibirla por código si la validación falla; se puede reintentar sin escribir el token con el mando.
- webOS incorpora un almacén adicional de CA públicas actualizado en compilación; nunca se desactiva la comprobación TLS.
- Diagnósticos específicos de Cloud y de almacenamiento de ajustes; claves opcionales de metadatos vacías se eliminan en lugar de guardar valores vacíos. Pendiente de CI y prueba en LG.

## [Marea 2.4.0+23] — 2026-12-17
- Configuración de Marea TV con código de seis dígitos y autorización en la tele, cifrado con claves efímeras independientes del PIN.
- Mensajes de error específicos para versiones incompatibles, código, autorización y validación Cloud.
- Incluye la corrección de la prueba de tráileres y las mejoras visuales de TV de la rama más reciente. Pendiente de CI y prueba física.

## [Sin publicar] — rama `audit/optimizacion-y-rediseno` (2026-12-14)

### Enviar a Marea TV
- Nuevo botón «Enviar a la TV» en la ficha de película y en cada episodio (iPhone y Android). La tele (app Marea para LG webOS o Samsung Tizen) reproduce desde Usenet con su propia cuenta, en calidad original; el móvil hace de mando (pausa, ±10/30 s, barra, detener) y guarda el punto en «Seguir viendo».
- Emparejado con código de 6 cifras en pantalla, órdenes firmadas, sin credenciales en tránsito. Descubrimiento por la red local sin multicast, con entrada manual de IP.
- Texto del permiso de red local de iOS actualizado para mencionar Marea TV.
- «Copiar biblioteca a la tele» (Gestionar biblioteca): pasa todos los NZB del teléfono a Marea TV en lotes firmados para verlos allí sin el móvil ni indexador. La tele descarta los que ya tiene; el móvil recuerda lo enviado y la siguiente vez solo manda lo nuevo. Se puede detener y reanudar; la biblioteca de la tele se actualiza sola.

### Toda la app de la tele con Bajamar
- La tele dibuja toda la app 1,5 veces más grande (lienzo de 1280×720 en una pantalla 1080p): Ajustes, búsqueda y diálogos se leen desde el sofá.
- Biblioteca: fondo Marea y carátulas que crecen y se iluminan en coral al enfocarlas con el mando.
- Ficha de película: carátula a la izquierda e información a la derecha; «Reproducir» enfocado al entrar.
- Ficha de serie: los capítulos al lado de la carátula, en filas de cristal con halo de foco; el mando empieza en el primer capítulo.
- Ya no aparece «1 calidades disponibles»: con varias copias de la misma calidad dice «2 copias de la misma calidad» (y «2 copias» en las fichas y capítulos).
- Las fichas de la biblioteca ya no se desbordan cuando el texto de calidades no cabe («2 calidades» en una línea con «…»).
- Pruebas: se actualizan las dos que buscaban los textos antiguos de calidad y se añaden pruebas de mando para la biblioteca y las fichas.

### Inicio de la tele (LG / Samsung) con Bajamar
- Inicio propio para la tele, pensado para verse a 3 metros: saludo grande, tarjetas de 560×220 con iconos de 56 px (antes 21 px) y textos de 34 px (antes 14 px). Al enfocarlas con el mando crecen y se iluminan en coral.
- El fondo toma el tono de lo último que viste, como en el iPhone; «Sigue la corriente» aparece en fila con carátulas y textos más grandes.
- «Quitar del historial» pasa a un botón debajo de cada tarjeta. Antes, al bajar con el mando, el foco caía en la «×» y se podía borrar un título sin querer.
- Textos del Inicio traducidos al español («Catálogo», «Buscar en el indexador»).
- Móvil y ordenador no cambian.

### Nuevo logo e icono «Marea alta» (propuesta L1, elegida 2026-12-17)
- Icono nuevo en todos los aparatos: iPhone, Android, Android TV (también el banner), Mac, Windows, tele LG y Samsung. Es un play coral con la marea subiendo dentro, con volumen, espuma y un halo cálido. La tele deja de usar el logo antiguo de Zanzibarr.
- El mismo símbolo dentro de la app: logo de la barra superior, botón central del dock (en un solo tono sobre coral), emparejamiento con la tele y pantallas de inicio.
- Sin cambios en identificadores, nombres de paquete, títulos de la tele ni firma.
- Se regenera con `GENERATE_MAREA_ICONS=1 flutter test test/marea_icon_export_test.dart --update-goldens` y `python tools/generate_icons.py`.

### Rediseño «Bajamar» (prototipo D3, elegido 2026-12-17)
- Cada título tiñe la pantalla con su propio color (Inicio, ficha de película y de serie); el tinte cambia con suavidad y respeta «reducir movimiento».
- Inicio: carrusel «Para esta noche» con carátulas grandes y centradas, las vecinas más pequeñas y atenuadas; «Ver ahora» reproduce la mejor versión (o abre la serie) y «Mi lista» se marca desde ahí. Es la propia biblioteca, barajada una vez al día; no hay recomendaciones inventadas.
- Dock de cristal esmerilado: el Inicio se desliza por debajo. El resto de destinos terminan encima del dock, como antes.
- Ficha: carátula centrada con halo de su color, título y datos centrados, «Reproducir» con un corazón redondo al lado y la versión elegida sobre cristal. El fondo oficial de TMDB, si existe, queda como un brillo difuminado detrás.
- Reproductor (móvil y escritorio): controles inferiores en un panel flotante redondeado y botones superiores en píldoras; sin desenfoque sobre el vídeo para no gastar GPU.
- La tele no cambia: tiene sus propias pantallas.

### Mejoras visuales (2026-12-17)
- Sin carátula de TMDB, cada título tiene un póster propio: degradado de la paleta Marea según el título (siempre el mismo color para el mismo título), la onda y el título pintado como cartel. Sustituye a los cuadros grises con icono en Inicio, Catálogo, ficha y «Seguir viendo».
- La ficha sin fondo usa el tono del título y ya no muestra «Sinopsis no disponible».
- Capítulos sin nombre: «Capítulo 3» con «1x03» debajo, en vez de «1x03» dos veces.

### Reproductor, versiones y tráilers (propuestas A2, B1 y C1)
- Reproductor (A2 «Mínimo»): nunca muestra el nombre del archivo, la extensión ni la URL. Barra superior, mensajes de estado, Chromecast, pestañas y el mando del móvil usan el título humano («Faro norte» o «Mareas vivas · T1 · E3»), tomado de la biblioteca o limpiado del nombre. Mientras arranca, pantalla negra con la onda Marea, el título y una sola palabra de estado (respeta «reducir movimiento»); se funde con el vídeo al empezar. Igual en el móvil/escritorio y en la tele. El nombre técnico sigue en «Información técnica».
- Versiones (B1 «Tarjetas»): nuevo selector en hoja inferior con una tarjeta por versión para películas y episodios: resolución grande, chips (Dolby Vision, HDR10, Atmos, 5.1, HEVC, Remux…), audio (Castellano, Dual, Latino, VOSE, Multi) y tamaño si el nombre lo indica, y etiquetas Recomendada / Mejor calidad / Más compatible / Más ligera. La recomendada prioriza audio en español y la mejor resolución que el aparato reproduce bien (1080p en móvil, 4K en tele y ordenador) y es la que se reproduce por defecto. Las copias idénticas se agrupan en «N copias más».
- Tráilers (C1): botón «Ver tráiler · ES» en la ficha de película y de serie de la biblioteca, solo si TMDB tiene un tráiler en castellano de España (nunca latino ni otro idioma; si no hay, no aparece nada). En series, el de la serie. La respuesta se guarda 7 días. El catálogo en español aplica el mismo filtro.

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
