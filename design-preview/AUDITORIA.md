# Marea — Sagas inteligentes, salto de introducción y reproductor

**Fases 1 y 2: auditoría y propuestas visuales.** Rama `dev/sagas-smart-intro`, creada desde `integrate/marea-2.4-r2-reproductor` @ `c955794` (20-12-2026, build 44).

En esta fase no se ha tocado código de la app. Tampoco la biblioteca, el catálogo de Cloudflare R2, Usenet ni el reproductor.

**Galería:** `design-preview/index.html`. Se abre con doble clic y no necesita red ni credenciales.

**Capturas:** `design-preview/capturas/S0…S4.png` (sagas) y `P0…P4.png` (reproductor).

## 1. Estado actual de la app (auditoría)

### Lo que ya existe y se reutiliza

| Área | Dónde | Qué hace hoy |
|---|---|---|
| Sagas | `lib/library/saga_discovery*.dart`, `assets/marea_sagas.json` (3c201ff) | Hay 1356 sagas en una lista hecha a mano, con orden narrativo o de estreno, que se cruzan con `belongs_to_collection` de TMDB. Solo se muestran los títulos **disponibles** y solo si hay al menos 2. La pantalla es una lista Material sencilla, sin progreso ni estados. |
| Metadatos | `MediaMetadata.collectionId/collectionName/releaseDate` | El id oficial de colección ya se guarda en la caché de metadatos. |
| Visto / progreso | `playback_history.dart` (`PlaybackHistoryStore`, `WatchedEpisodeStore`), `library_watch_state.dart` | El historial y el estado de visto se guardan **por ruta NZB**. Las series ya cuentan los episodios lógicos (1080p y 4K son el mismo episodio). Las películas no. |
| Calidad | `quality_pills.dart` (Q1), `version_picker.dart` | Pastillas por calidad, con una sola copia por resolución (c955794). |
| Intro | `lib/player/intro_markers.dart` | Marcas **manuales**: el usuario marca inicio y fin, y esas marcas se comparten por **temporada** con los mismos segundos. No salta nunca solo. |
| Créditos | `up_next_overlay.dart`, `player_screen.dart:1045` | Lee los capítulos del archivo (`chapter-list` de mpv) y solo confía en etiquetas explícitas de créditos (≥75 % de la duración). |
| Siguiente capítulo | `up_next_overlay.dart` | Tarjeta abajo a la derecha con una cuenta atrás de 15 s, «Cancelar» y «Siguiente capítulo». |
| Estás viendo | `now_watching_banner.dart` | Rótulo arriba a la izquierda. Se ve 6 s al empezar y vuelve a aparecer con los controles. |
| Reproductor | `media_kit` (libmpv + FFmpeg) | El vídeo llega por streaming desde Usenet con el motor Rust (descarga perezosa por segmentos). |

### Riesgos detectados

1. **Intro manual compartida por temporada (riesgo alto).** Las marcas aplican el mismo rango de segundos a todos los episodios de la temporada. Si un capítulo tiene una escena previa más larga o más corta, el botón aparece encima de la historia y saltaría escenas. Esto contradice el principio «precisión antes que cantidad». Propuesta: en la fase 3, guardar las marcas **por episodio** y usar la temporada solo como pista, nunca como verdad.
2. **El progreso de las películas va por archivo.** Si se empieza en 1080p y se sigue en 4K, el progreso se pierde. Las sagas necesitan una identidad lógica: `tmdb:movie:<id>`, más la duración para distinguir montajes.
3. **Las sagas solo ven lo disponible.** Para contar «8 en la colección, 6 disponibles» hace falta `GET /collection/{id}` (los `parts`) y guardarlo en caché.

### Builds automáticos

`dev/sagas-smart-intro` **no dispara ningún workflow**. Solo se compila solo al hacer push a `integrate/marea-2.4-r2-reproductor` y `feature/marea-r2-library`, o al crear tags `v*` (`release.yml`). Todo lo demás es `workflow_dispatch`. Revisado en `.github/workflows/*.yml`.

## 2. Investigación

### Colecciones y progreso

- TMDB expone `belongs_to_collection` en `/movie/{id}` y las películas de la colección en `GET /collection/{id}` (`parts`, con fecha y póster). Es la fuente oficial para agrupar sin fiarse de títulos parecidos.
- En foros de Infuse y Plex se piden sobre todo tres cosas: ver las colecciones en una sección propia, ocultar o filtrar lo ya visto y que se respete el estado de visto. Infuse importa las colecciones de películas de Plex, pero no las de series.
- Decisión: el agrupamiento se hace **solo** por id de colección TMDB o por la lista curada que ya tenemos. Nunca por nombre.

### Detección de intros

- **Plex** analiza el audio del principio de cada episodio y busca segmentos que se repiten dentro de la misma temporada. Ignora intros de menos de 20 s y las que acaban pasada la mitad del episodio. Falla con voces encima de la música y solo analiza una copia de cada episodio.
- **Jellyfin Intro Skipper** usa huellas acústicas Chromaprint comparando episodios. Necesita un FFmpeg compilado con Chromaprint y varios episodios por temporada. Sus propios autores avisan de que puede haber falsos positivos.
- **Quejas habituales:** el salto cae en el lugar equivocado; escenas previas o logos que se toman por la intro (por ejemplo, el logo de Paramount en Lower Decks); y temporadas en las que no salta nada.
- **Licencias:** Chromaprint original es LGPL-2.1 en conjunto, porque incluye código de FFmpeg. Hay ports en Rust (`rusty-chromaprint` aparece como MIT); antes de usarlo hay que revisar que no arrastre código derivado de FFmpeg.

### ¿Es viable en el iPhone? Conclusión honesta

Marea no tiene los archivos en local: los lee de Usenet por segmentos que llevan **audio y vídeo mezclados**. Sacar la huella de audio de los primeros ~10 minutos de cada episodio obliga a descargar esos minutos completos, con vídeo incluido. En 1080p eso son unos 0,5–1 GB por episodio, así que analizar una temporada de 10 episodios cuesta **varios GB**. **En el móvil no es razonable hacerlo de golpe.**

Alternativas, de menos a más coste:

1. **Capítulos del archivo** (ya los leemos para los créditos). Solo valen con etiquetas explícitas como «Intro», «Opening» u «OP» y en posiciones plausibles. Coste cero.
2. **Huella pasiva.** Mientras el usuario ve un episodio, los datos ya se descargan, y se aprovechan para calcular la huella de esos minutos sin descargar nada extra. Necesita acceso al audio decodificado. Con libmpv se puede abrir una segunda instancia sin vídeo y con `ao=pcm` sobre lo ya descargado en caché; **hay que comprobar en iOS que `ao_pcm` está compilado**, no está verificado. Con 2–3 episodios vistos de una temporada, el sistema confirma la intro de los siguientes.
3. **Análisis opcional** de la temporada, solo con Wi-Fi y cargando, y con aviso del consumo de datos.

**Recomendación:** empezar por 1 y 2, mantener 3 desactivado y no modificar el reproductor hasta que lo apruebes.

## 3. Sistema de confianza propuesto (para la fase 3)

| Nivel | Criterio provisional (se calibrará con pruebas) | ¿Muestra botón? |
|---|---|---|
| Alta | La misma huella aparece en al menos 3 episodios de la temporada y los límites de **este episodio** salen de su propia coincidencia, o hay un capítulo «Intro» explícito que coincide con la huella. Duración entre 15 y 120 s y fin antes de la mitad del episodio. | Sí |
| Media | Coincide con 2 episodios, o solo hay capítulo explícito sin huella. | No (solo se guarda) |
| Baja | Coincidencia corta, límites inestables o versión de archivo distinta. | No |
| No detectada | Sin evidencia. | No |

Por cada detección se guarda en local: episodio, temporada, archivo y huella del archivo, inicio, fin, método, evidencias, nivel y versión del algoritmo. Los resultados se invalidan si cambia el archivo o la versión del algoritmo. Nunca se salta solo, y «Deshacer» vuelve al punto anterior durante 6 s.

Los umbrales de la tabla **son de partida, no precisión demostrada**. Se ajustarán con material propio o sintético y se dará prioridad a que haya cero falsos positivos.

## 4. Propuestas visuales

Hay **diez propuestas**. Las ocho que pediste más una de cada tipo con el diseño actual, que es el que te gusta.

- **Sagas:** S0 Marea actual, S1 Cinematográfico premium, S2 Cronología inteligente, S3 Colección inmersiva, S4 Marea Signature.
- **Reproductor:** P0 Marea actual, P1 Cinematográfico (I1), P2 Cristal premium (I2), P3 Progreso dinámico (I3), P4 Marea Signature (I4). Cada una incluye «Saltar intro», «Deshacer», «Estás viendo» y «Siguiente capítulo» con cuenta atrás.

Todas usan la misma saga simulada, «Crónicas de Bajamar»: 8 películas, 6 disponibles y 3 vistas, es decir, 37,5 % de la saga y 50 % de lo disponible.

Reglas comunes:
- Las películas no disponibles no tienen botón de reproducir ni descargan nada.
- El progreso va con la película, no con el archivo.
- Los botones del reproductor suben sobre los subtítulos y los controles y no los tapan nunca.

La tabla comparativa y mi recomendación están dentro de la galería. Las puntuaciones son valoraciones de diseño, no medidas.

## 5. Siguiente paso

**Fase 2 terminada: queda esperando tu elección.** No se implementa nada hasta que elijas las propuestas de sagas y de reproductor, o una combinación, y lo apruebes.
