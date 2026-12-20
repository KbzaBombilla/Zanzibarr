# Marea: sagas, «Saltar intro» y reproductor (informe de la fase 3)

- **Rama:** `dev/sagas-smart-intro`. Está solo en local: no se ha subido, no ha lanzado ninguna compilación y no hay release ni IPA.
- **Combinación aprobada:**
  - Sagas: S0, con el indicador de marea de S4 y la línea de etapas de S2.
  - Reproductor: «Saltar intro» y «Deshacer» de P4, la cuenta atrás de P3 y «Estás viendo» de P1.

## Lo que hace ahora la app

### Sagas

- **Progreso:** cada saga muestra el indicador de marea. El agua marca lo visto de lo disponible y el aro, la saga entera. Debajo va la línea de etapas, con un tramo por película:
  - laguna: vista;
  - coral: empezada, con la parte vista;
  - gris: pendiente;
  - discontinua: no la tienes.
- **Página de la saga:**
  - Cabecera con «8 películas · 6 disponibles», el porcentaje de la saga y el de lo disponible, y el tiempo que queda.
  - Botón «Continuar · título» (o «Empezar · título»). Cuando lo has visto todo, aparece «Has visto todo lo disponible» en lugar del botón.
  - Se mantienen los chips de orden que ya tenías.
- **Películas que no tienes:** aparecen con su nombre y póster, sacados de TMDB en modo solo lectura. No tienen botón de reproducir y nunca se buscan ni se descargan.
- **Marcar a mano:** en cada película puedes elegir «Marcar como vista / pendiente».

### Progreso por película

- El progreso ya no va por archivo. Si empiezas una película en 1080p y la abres en 4K, sigue donde la dejaste, siempre que sea el mismo montaje (la duración tiene que coincidir con un margen de ±90 s o del 1,5 %). Un montaje del director no hereda la posición.
- Una película cuenta como vista al terminarla o al pasar del 92 %, para que los créditos no la dejen a medias.
- El historial «Seguir viendo» por archivo no se ha tocado.

### «Saltar intro»

- **Nunca salta solo.** El botón solo aparece cuando la confianza es alta, es decir, en uno de estos dos casos:
  - la intro la marcaste tú en **ese mismo capítulo**;
  - el archivo trae un capítulo llamado «Intro» u «Opening» que coincide (±3 s) con la marca de la temporada, y es plausible: dura entre 15 y 150 s, empieza en los primeros 10 minutos y acaba antes de la mitad del capítulo.
- **Las marcas nuevas se guardan por capítulo.** La marca de temporada se queda solo como pista, porque las escenas previas cambian de un capítulo a otro.
- **Deshacer:** tras saltar aparece «Intro saltada · Deshacer» durante 6 s.
- **Registro:** cada decisión (método, confianza y versión del algoritmo) se guarda en el dispositivo. No se envía a ningún sitio.
- **Botón:** está abajo a la derecha, por encima de los subtítulos y de la barra de controles. En la tele recibe el foco del mando; en el móvil no le quita las teclas al reproductor.

### Siguiente capítulo y «Estás viendo»

- **Siguiente capítulo:** la cuenta atrás de 15 s rellena el propio botón «Siguiente capítulo», y el texto se lee bien en todo momento. «Cancelar» y las demás opciones siguen igual. Además, la cuenta atrás ya sale en castellano («Empieza en 5 s»); antes salía en inglés.
- **Estás viendo:** pone «ESTÁS VIENDO» en pequeño, la serie en grande y el distintivo «T1 E3 · Temporada 1 · Capítulo 3».
  - Al empezar aparece abajo a la izquierda durante 6 s.
  - Con los controles abiertos pasa arriba, para no taparlos.

### Interruptores para volver atrás

En **Ajustes → Reproducción** hay dos interruptores, los dos activados: «Saltar intro inteligente» y «Progreso de sagas». Al desactivarlos vuelve exactamente el comportamiento anterior, sin reinstalar.

## Cambio que debes conocer

Con «Saltar intro inteligente» activado, una marca hecha para la temporada **ya no muestra el botón en los demás capítulos**. Es la regla «precisión antes que cantidad»: evita saltarse escenas de la historia cuando la intro se mueve. Si prefieres el comportamiento de antes, desactiva el interruptor.

## Lo que no se ha hecho (y por qué)

- **Detección automática por audio (huella acústica):** no está implementada. Hay que confirmar antes que el reproductor de iOS puede entregar el audio ya descargado (`ao=pcm` de libmpv), y eso no está verificado. Tampoco se descarga nada extra para analizar.
- **Lo que no se ha tocado:** el reproductor por dentro (decodificación y streaming), Usenet, Cloudflare R2, la biblioteca y los manifests.

## Pruebas (ejecutadas en este PC)

| Comprobación | Resultado |
|---|---|
| `flutter analyze lib test` | 0 errores, 0 avisos |
| Pruebas nuevas | 19, todas pasan (más 6 de capturas que solo se ejecutan si se activan) |
| `flutter test` completo | 556 pasan, 28 omitidas y 13 fallan. Las 13 fallan igual **sin** estos cambios: scripts de shell en Windows, firma de Android y TV, librería Rust sin compilar y 2 pruebas de calidad del commit c955794 |
| `cargo test` | 352 pasan, 0 fallan (Rust sin cambios) |
| `cargo clippy -D warnings` | Falla con 2 avisos nuevos de Rust 1.100 en código existente, ajeno a esta rama |

Se adaptaron dos pruebas existentes:
- La de «Estás viendo», por el nuevo diseño P1.
- La de navegación con el mando en Ajustes, que necesita 2 pasos más por los dos interruptores nuevos.

**Sin verificar:** no se ha compilado para iPhone ni para la tele, ni se ha probado en un dispositivo real.

## Capturas reales (widgets de la app, datos inventados)

Están en `design_previews/marea_25/`:
- `saga_en_curso.png`
- `saga_sin_empezar.png`
- `saga_completa.png`
- `reproductor_saltar_intro.png`
- `reproductor_deshacer.png`
- `reproductor_siguiente.png`
