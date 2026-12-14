# DESIGN_PROPOSALS — Cinco propuestas visuales y nuevo nombre

**Estado: a la espera de elección.** Ninguna propuesta se ha implementado en la app (Fase 7 bloqueada hasta que elijas).

## Cómo verlas

- Prototipo navegable: abre `design_previews/prototype/index.html` en un navegador (no necesita servidor ni red). Barra superior: propuesta A–E, «Comparar las 5», pantalla (15) y dispositivo (iPhone 17 Pro Max 440×956, iPad, escritorio, TV 1080p). Las carátulas, pestañas, botones y hojas son navegables.
- Capturas: `design_previews/<A–E>/NN-pantalla.png` (15 pantallas en iPhone 17 Pro Max), `full-home.png` / `full-show.png` (pantalla entera con scroll), `ipad-home.png`, `desktop-movies.png`, `tv-home.png`.
- Comparativas lado a lado: `design_previews/compare/NN-pantalla.png`.
- Nombres y logotipos: `design_previews/branding/index.html` y `names-and-logos.png`.
- Regenerar capturas: `python design_previews/capture.py` (Chrome + Pillow).

Todos los datos (títulos, sinopsis, repartos, carátulas abstractas, cifras) son **ficticios**; no se usa ninguna imagen ni marca real ni servicios externos.

## Pantallas cubiertas (cada propuesta)

1 Inicio · 2 Películas · 3 Series · 4 Ficha de película · 5 Ficha de serie · 6 Selector de temporadas · 7 Selector de episodios · 8 Selector de calidades · 9 Seguir viendo · 10 Favoritos · 11 Buscador · 12 Ajustes · 13 Gestión de biblioteca · 14 Reproductor (horizontal) · 15 Vacío / error / carga (skeleton).

## Las cinco propuestas

| | A · Cinematic Premium | B · Apple Native | C · OLED Cinema | D · Modern Media Library | E · Signature («Marea») |
|---|---|---|---|---|---|
| Idea | Plataforma de cine de alta gama | Se siente parte de iOS | Negro puro, inmersivo | Gestión rápida de bibliotecas enormes | Identidad propia, mezcla de las cuatro |
| Inicio | Héroe a sangre 600 px, carriles grandes, ranking con números | Título grande, «A continuación», secciones con «Ver todo» | Tarjeta héroe flotante, etiquetas en versalitas | Buscador + estadísticas + filtros rápidos + lista compacta | Saludo, tarjeta «Tu corriente de hoy», carriles con onda |
| Navegación | Barra inferior con degradado y punto dorado | Tab bar translúcida con material | Cápsula flotante centrada, solo iconos | Barra inferior con «Gestión» | Dock flotante con botón central «Seguir viendo» |
| Catálogo | Rejilla 3 columnas sin texto | Segmented control + rejilla 3 | Rejilla 2 grande + botón flotante de filtros | Lista con datos técnicos ⇄ rejilla 4, filtros por género/año/calidad/idioma | Rejilla 3 con esquina «gota» + índice A–Z |
| Ficha | Cabecera 520 px, título serif | Centrada, sin carátula, estilo App Store | Mayúsculas, temporadas como números «01 02 03» | Compacta, «Marcar temporada como vista» | Siguiente episodio destacado con degradado laguna |
| Reproductor | Título serif, herramientas a la izquierda | Controles en paneles de vidrio | Solo play + línea de 2 px con brillo | Panel técnico (códec, HDR, búfer, bitrate) y capítulos | Play coral «gota», herramientas laguna |
| Tipografía | Georgia (display) + Segoe/SF | SF Pro / Segoe UI Variable | Bahnschrift / DIN | Segoe UI Variable | Segoe UI Variable Display 800 |
| Acento | Dorado `#E8B45A` | Azul sistema `#0A84FF` | Turquesa `#5CF2D6` | Índigo `#7C9CFF` + verde `#55D6A5` | Coral `#FF8A5C` + laguna `#3FC7C2` |
| Radios | 4–10 px (sobrio) | 10–14 px | 16–28 px | 6–12 px | 18/18/18/4 px (gota) |

### Sistema de diseño (común a todas, valores por propuesta)

Cada propuesta define en `design_previews/prototype/themes.js` los tokens: fondo, superficies (2 niveles), línea, texto (3 niveles), acento primario y secundario, color sobre acento, peligro, éxito, radios (normal, grande, píldora), tipografía de texto y de titulares (peso y tracking) y fondo de navegación. Los componentes reutilizables (`components.js`) son: carátula, fotograma de «Seguir viendo», tarjeta de continuar, chips, etiquetas técnicas, anillo de progreso, hojas modales, filas de ajustes, banners de error, skeletons y estados vacíos. Accesibilidad prevista: objetivos táctiles ≥ 44 pt, contraste AA del texto principal en todas las paletas, etiquetas `aria-label` en botones de icono y Dynamic Type (a implementar en Flutter con `MediaQuery.textScaler`).

### Animaciones previstas

A: fundidos lentos (320 ms, ease-out) y parallax suave en el héroe. B: transiciones nativas (push, hojas con detents, colapso del título grande). C: apariciones por opacidad sin desplazamiento (menos consumo y ruido). D: mínimas (150 ms), prioridad a la respuesta. E: «marea»: 240 ms con rebote suave y la onda del progreso que avanza.

## Seguir viendo (todas las propuestas)

Cada elemento muestra fotograma, título oficial, temporada/episodio, barra de progreso, tiempo restante, botón de continuar, menú (continuar, ir a la ficha, marcar como visto, quitar del historial y su fotograma) y acceso a la ficha. La etiqueta de la imagen indica la fuente según la jerarquía: fotograma → imagen del episodio → fondo oficial → carátula → estado alternativo. Nunca se muestran rutas, hashes ni nombres técnicos.

## Selector de calidades

Insignia grande de resolución, etiquetas de HDR/Dolby Vision, códec, audio y canales, idiomas y tamaño **solo si se conocen** (la versión 720p de ejemplo no muestra tamaño). El nombre de archivo original queda en «Información avanzada».

## Nombre nuevo

Recomendado: **Marea** (identidad de la propuesta E). Alternativas: Faro, Fotograma, Bóveda, Ondina, Kinora. Antes de adoptarlo hay que comprobar marcas (OEPM/EUIPO) y App Store. Propuesta técnica: cambiar solo el nombre visible (`CFBundleDisplayName`, título de la app y textos), **sin** cambiar bundle ID ni claves de almacenamiento, para no perder datos al actualizar. La licencia MIT original y su copyright deben conservarse.

## Funcionalidades adicionales valoradas

Prioridad alta (mejoran el uso diario): filtros por género/año/calidad, búsqueda instantánea, marcado de visto por temporada, lista de pendientes, configuración de secciones de Inicio, densidad de carátulas, vaciar caché sin tocar datos, exportar/importar favoritos y copia de seguridad de configuración. Prioridad media: colecciones automáticas (por saga/género/calidad), recomendaciones locales basadas en géneros vistos, estadísticas personales con datos reales. Descartadas por ahora: funciones sociales o de popularidad (no hay datos reales que las respalden).

## Decisión (2026-12-14)

Elegido: **propuesta E** y nombre **Marea**.

### Aplicado en la app (fase 1)
- `lib/theme/marea_theme.dart`: sistema de diseño completo en un solo sitio. Coral `#FF8A5C` (acción), laguna `#3FC7C2` (estado: progreso, foco de TV, campos activos), fondo `#0B0F14`, superficies `#121922`/`#1A2430`, texto `#F2EFE8`; variante clara arena `#F6F2EA`. Botones en píldora, radios 14/22, títulos 800 con tracking negativo, barra inferior, pestañas, chips, deslizadores, interruptores, diálogos, hojas inferiores, avisos y tooltips.
- Esquina «gota» asimétrica en todas las carátulas de la biblioteca (`MareaShapes.drop`).
- Logotipo vectorial (`MareaMark`, `MareaLockup`) en la cabecera del catálogo, en la pantalla de arranque y en el inicio de escritorio/TV; divisor de onda (`MareaWaveDivider`).
- Iconos de app regenerados para iOS, macOS y Android (`design_previews/branding/tools/make_icons.py`, maestro en `design_previews/branding/marea-icon-1024.png`).
- Nombre visible «Marea»: `CFBundleDisplayName` (iOS, macOS), `android:label`, título de la app, `appTitle` en los 15 idiomas, ruta de Archivos en Ajustes de biblioteca.
- Capturas reales de Flutter (no del prototipo): `design_previews/marea_app/` (catálogo oscuro y claro, ficha de serie), generadas con `test/marea_screenshots_test.dart`.

### Sin cambiar, a propósito
Bundle ID, App Group, nombres del llavero, carpetas de datos (`nzb_library`, cachés), `CFBundleName`, nombre del paquete Dart (`zanzibarr`), fuentes de subtítulos «Zanzibarr Sans/Serif/Mono» (los ajustes guardados del usuario las referencian) y el copyright MIT original. Cambiar cualquiera de ellos haría perder la biblioteca, el historial o las credenciales al actualizar.

### Fase 2 (implementada)
- Pestaña **Inicio** «Tu corriente de hoy»: saludo, tarjeta destacada de Seguir viendo con carril del resto, divisor de onda y carriles de Películas, Series y Mi lista con «Ver todo» (abre el catálogo en la pestaña correcta). Solo datos reales; no hay secciones inventadas («recién añadidas» queda fuera porque la biblioteca no guarda fecha de alta).
- **Dock** flotante: Inicio · Catálogo · botón central con el logotipo (Seguir viendo) · Mi lista · Ajustes. Etiquetas de accesibilidad y foco de TV.
- **Ficha** con fondo oficial a sangre (o fondo diseñado), carátula «gota» superpuesta, botón Reproducir único que elige la mejor calidad, y **hoja inferior de calidades** (copias alternativas incluidas). Información técnica y eliminar copia siguen disponibles para la versión elegida.
- **Reproductor**: paneles, deslizadores y acentos con la paleta Marea (coral para acción, laguna para el progreso).
- **Movimiento de marea**: transiciones de 240 ms (fundido + subida con asentamiento suave) y cambio de pestañas animado.
- Tests: `test/marea_home_test.dart`. Capturas reales: `design_previews/marea_app/`.

### Pendiente
- Ajustes, búsqueda de indexadores y pantalla de reproductor sin rediseño de maquetación (solo tema/paleta).
- Verificación en iPhone real y compilación de la IPA.
- Comprobación de marca «Marea» (OEPM/EUIPO/App Store): **no realizada**.
