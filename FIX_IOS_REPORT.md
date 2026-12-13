# FIX_IOS_REPORT.md — Reparación del selector de NZB en iOS

## 1. Resumen

Zanzibarr v2.3 abre bien en iPhone (instalado con Sideloadly), pero al pulsar
**«Seleccionar NZB y reproducir»** no aparecía el explorador de archivos y salía:

```
No se pudo abrir el archivo NZB: Invalid argument(s):
The provided type group Instance of 'XTypeGroup'
should either allow all files, or have a non-empty
"uniformTypeIdentifiers".
```

Este documento explica la causa, el arreglo aplicado (sin tocar otras
funciones ni la interfaz), el workflow para compilar el IPA en la nube y cómo
instalarlo. El arreglo afecta **solo a iOS**; el resto de plataformas quedan
exactamente igual.

## 2. Causa raíz

El selector está en `lib/app_shell.dart`, método `_pickAndPlay`:

```dart
const typeGroup = XTypeGroup(label: 'NZB', extensions: ['nzb']);
final file = await openFile(acceptedTypeGroups: [typeGroup]);
```

El plugin `file_selector_ios` implementa el selector con
`UIDocumentPickerViewController`, que **solo entiende identificadores de tipo
uniforme (UTI)** y **no** las extensiones (`extensions`). Si un `XTypeGroup`
no permite todos los archivos y no trae `uniformTypeIdentifiers`, el plugin
lanza el error de arriba **antes de abrir el explorador**. Como `.nzb` no es un
UTI conocido por el sistema y solo se pasaba `extensions: ['nzb']`, en iOS el
grupo quedaba vacío de UTIs → excepción.

En Android, Windows, Linux y macOS ese mismo código funciona porque esas
implementaciones sí usan `extensions`. Por eso el fallo era exclusivo de iOS.

Revisadas las incidencias del repositorio: **no había ninguna abierta** sobre
este fallo (las relacionadas con «nzb» eran de Android o de descarga, no del
selector de iOS).

## 3. Cambios realizados (registro de modificaciones)

Tres archivos, 140 líneas añadidas, 2 eliminadas. Parche: `FIX_IOS.patch`.

### 3.1 `lib/app_shell.dart`
- `_pickAndPlay` ahora pide los filtros a un método nuevo `_nzbTypeGroups()`
  en vez de un `XTypeGroup` fijo.
- Nuevo `_nzbTypeGroups()`: **por plataforma**.
  - **iOS**: usa `uniformTypeIdentifiers: ['org.zanzibarr.nzb', 'public.xml',
    'public.data']`. El primero es nuestro UTI propio (declarado en el
    Info.plist); `public.xml`/`public.data` son respaldo para que el
    explorador **siempre abra** y deje elegir el archivo aunque iOS no asocie
    la extensión (p. ej. en una app sin firmar o recién instalada).
  - **Resto de plataformas**: se conserva el filtro original por extensión
    `extensions: ['nzb']`. Sin regresión.
- Nuevo `_looksLikeNzb(XFile)`: tras elegir, valida que sea un NZB (por
  extensión `.nzb`, y si no, inspeccionando la cabecera en busca de `<nzb` o de
  la DTD `newzbin.com/DTD/2003/nzb`). Si no lo es, se muestra el error normal
  (reutiliza el mensaje localizado `errorOpenNzb`, sin textos nuevos) en vez de
  dejar que el motor falle luego. La cancelación del explorador (`file == null`)
  se sigue tratando como antes: no hace nada.
- `kIsWeb`, `defaultTargetPlatform` y `TargetPlatform` ya vienen de
  `package:flutter/material.dart`; `XFile` de `file_selector`. **No se añaden
  imports ni dependencias.**

### 3.2 `ios/Runner/Info.plist`
- **`UTExportedTypeDeclarations`**: declara el UTI `org.zanzibarr.nzb`
  (conforme a `public.xml` y `public.data`, extensión `nzb`, MIME
  `application/x-nzb`). Es el «registro de un UTType específico para la
  extensión NZB».
- **`CFBundleDocumentTypes`** + **`LSSupportsOpeningDocumentsInPlace`**: asocia
  los `.nzb` a Zanzibarr para que el sistema reconozca el tipo en el selector.
  **Limitación:** iOS podrá ofrecer «Abrir en Zanzibarr» desde Archivos, pero
  la app todavía **no procesa** el archivo que le llega así (no tiene ningún
  manejador de archivos entrantes); solo se abrirá la app. Para reproducir, usa
  «Seleccionar NZB y reproducir». Gestionar los archivos entrantes queda como
  mejora pendiente.

### 3.3 `.github/workflows/ios-fixed-build.yml` (nuevo)
- Copia de los pasos del `ios-build.yml` original (runner `macos-latest`,
  Flutter `3.44.6`, Rust `aarch64-apple-ios`, `flutter build ios --release
  --no-codesign`, empaquetado `Payload/` → `.ipa`), cambiando **solo** el
  nombre de salida a **`Zanzibarr-iOS-Fixed.ipa`** y del artefacto a
  `Zanzibarr-iOS-Fixed`. Disparo manual (`workflow_dispatch`) y reutilizable
  (`workflow_call`). No requiere cuenta de Apple Developer de pago.
- El `ios-build.yml` original **no se toca**.

## 4. Cómo obtener el IPA (GitHub Actions — pasos que haces tú)

La compilación de iOS exige macOS, así que se hace en la nube con un runner
macOS de GitHub Actions (gratis en repos públicos). Intervenciones tuyas:

1. **Fork** del repo en tu cuenta de GitHub: en
   <https://github.com/envermeister/zanzibarr> → botón **Fork**.
2. **Aplica los cambios** a tu fork, de una de estas dos formas:
   - *Con el parche:* en un clon de tu fork, copia `FIX_IOS.patch` a la raíz y
     ejecuta `git apply FIX_IOS.patch`, luego `git commit -am "fix(ios): NZB
     file picker UTI"` y `git push`.
   - *A mano:* copia los 3 archivos cambiados (`lib/app_shell.dart`,
     `ios/Runner/Info.plist`, `.github/workflows/ios-fixed-build.yml`) a tu
     fork y haz commit/push.
3. En tu fork → pestaña **Actions** → si pide activarlas, acéptalo.
4. Abre el workflow **«iOS build (Fixed)»** → **Run workflow** → rama `main` →
   **Run**.
5. Al terminar (~10-15 min), entra en la ejecución y descarga el artefacto
   **`Zanzibarr-iOS-Fixed`** (un zip que contiene `Zanzibarr-iOS-Fixed.ipa`).

> Nota: el `.ipa` sale **sin firmar** a propósito; se firma en tu equipo al
> instalarlo con Sideloadly. No se guardan credenciales en el repositorio.

## 5. Cómo instalar el IPA (desde Windows)

1. Descomprime el artefacto para obtener `Zanzibarr-iOS-Fixed.ipa`.
2. Abre **Sideloadly**, conecta el iPhone por USB, arrastra el `.ipa`, pon tu
   Apple ID y pulsa **Start** (metes tú la contraseña/2FA).
3. En el iPhone: **Ajustes → General → VPN y gestión de dispositivos** →
   confía en tu perfil.
4. Abre Zanzibarr, mete tu cuenta de Usenet y pulsa **«Seleccionar NZB y
   reproducir»**: ahora **sí** abre el explorador y puedes elegir el `.nzb`
   desde iCloud Drive, En mi iPhone, Descargas o Archivos.

Con Apple ID gratis la app caduca a los 7 días (reinstalar repitiendo
Sideloadly).

## 6. Informe de pruebas

**Comprobado aquí (Windows, sin Xcode):**
- `Info.plist` es un plist válido y contiene las 3 claves nuevas
  (`UTExportedTypeDeclarations`, `CFBundleDocumentTypes`,
  `LSSupportsOpeningDocumentsInPlace`) — verificado con `plistlib`.
- El YAML del workflow nuevo no tiene tabulaciones y replica el original válido.
- El parche aplica limpio sobre `HEAD` (3 archivos, 140/-2).
- Revisión lógica del Dart: filtro por plataforma, validación, manejo de
  cancelación y de error intactos; sin imports ni dependencias nuevas.

**Se ejecuta en CI (runner macOS), no reproducible en Windows:**
- `flutter pub get`, `flutter analyze`, `flutter build ios --release
  --no-codesign` y el empaquetado del `.ipa`. Si algo fallara, saldría en la
  ejecución de Actions.

**Motor Rust:** no se ha modificado, así que la integración Rust/Flutter no
cambia. La verificación de `rust` (tests/clippy, según `CLAUDE.md`) la cubre el
build de CI.

**Pruebas que requieren iPhone físico (las haces tú tras instalar):**
- El explorador abre al pulsar «Seleccionar NZB y reproducir».
- Se puede elegir un `.nzb` desde iCloud Drive / En mi iPhone / Descargas.
- Elegir un archivo que no sea NZB muestra el error, no un cuelgue.
- Cancelar el explorador no hace nada (sin error).
- Reproducción real: **solo con contenido tuyo o con derechos.**

## 7. Futuras compilaciones

- Cada vez que quieras un IPA nuevo: en tu fork → **Actions** → «iOS build
  (Fixed)» → **Run workflow**. No hace falta tocar nada más.
- Para traer cambios nuevos del repo original: en tu fork, **Sync fork**, y si
  hay conflicto con estos 3 archivos, conserva ambas partes (tus cambios de iOS
  + lo nuevo de arriba) y vuelve a lanzar el workflow.
- El workflow también es `workflow_call`, por si el `release.yml` quisiera
  invocarlo en el futuro.

## 8. Entregables

- Código corregido: `lib/app_shell.dart`, `ios/Runner/Info.plist`.
- Workflow reutilizable: `.github/workflows/ios-fixed-build.yml`.
- Parche aplicable: `FIX_IOS.patch`.
- Este informe: `FIX_IOS_REPORT.md`.
- IPA sin firmar: lo genera GitHub Actions (artefacto `Zanzibarr-iOS-Fixed`).

---

# Mejora 2 — «Mi biblioteca NZB» (catálogo desde carpeta)

## Qué hace
Una tarjeta nueva en el inicio, **«Mi biblioteca NZB»**, abre una rejilla con
tus NZB y sus carátulas. Tocar una película la reproduce; mantenerla pulsada
permite quitarla. No se ha cambiado nada de lo que ya existía: es una tarjeta y
una pantalla nuevas.

- **Títulos:** los NZB de Reborn tienen nombre hash y no llevan título dentro,
  así que se lee el `.manifest.json` del mismo nombre (`files[].original_name`
  del vídeo más grande). Si no hay manifest, se usa `<meta type="title">` del
  NZB y, si tampoco, el nombre del archivo. El texto se limpia con el
  `parseRelease` que ya trae la app (`Peli.2021.1080p…` → «Peli», 2021).
- **Carátulas:** con el servicio TMDB de la app (`MetadataService.lookup`),
  con su caché y su límite de peticiones. **Necesitas tu clave de API de TMDB
  en Ajustes**; sin ella se ven las fichas con título y año, y un aviso.
- **Cómo se añaden NZB:**
  - iPhone / Android / macOS: botón **Importar NZB** (selección múltiple).
    Elige los `.nzb` **y sus `.manifest.json`**; se copian a la carpeta interna
    de la app. (Leer una carpeta externa en sitio no es fiable ahí: iOS y
    Android restringen el acceso y la app de macOS va en sandbox.)
  - Windows / Linux: además, **Añadir carpeta**, que lee tu carpeta de Reborn
    en su sitio, sin copiar. «Dejar de leer esta carpeta» la quita.
- **TV:** la tarjeta no aparece (la TV no tiene selector de archivos). Llevarla
  a la TV requiere enviar NZB por la red local (mejora pendiente).

## Archivos
- Nuevos: `lib/library/local_library.dart` (escaneo, títulos, importación,
  carpetas guardadas en `nzb_library/folders.json` dentro del directorio de
  soporte de la app), `lib/library/local_library_screen.dart` (pantalla),
  `test/local_library_test.dart` (8 tests).
- Modificados: `lib/app_shell.dart` (tarjeta + navegación), textos en
  `lib/l10n/app_en.arb`, `app_es.arb`, `app_tr.arb` (inglés, español y turco;
  el resto de idiomas usan el inglés, como ya hace el proyecto) y los archivos
  generados `lib/l10n/app_localizations*.dart` (CI los regenera igualmente al
  hacer `flutter pub get`).
- Workflow: `ios-fixed-build.yml` añade un trabajo **checks** en Linux con
  `flutter analyze lib test` y `flutter test test/local_library_test.dart`.

## Pruebas
- **Aquí (Windows, sin Flutter):** ARB válidos (JSON), las 11 cadenas nuevas
  presentes en los 14 idiomas, parche coherente con el original, revisión
  manual del Dart frente a `flutter_lints` (sin imports sobrantes, sin `catch`
  vacíos, `dispose` del servicio de metadatos).
- **En Windows con Flutter 3.44.6 (sobre tu commit `a1faee7` + arreglos):**
  `flutter analyze lib test` sin avisos; los 8 tests nuevos pasan; suite
  completa 387 OK. Los 8 que fallan aquí fallan igual en el commit original
  (necesitan bash o la librería Rust compilada).
- **Primer intento en Actions falló** por un `import 'package:flutter/foundation.dart'`
  que faltaba en `app_shell.dart` y `local_library_screen.dart` (corregido), y
  `test/home_history_test.dart` necesitó un `ensureVisible` porque la tarjeta
  nueva baja el historial fuera de la pantalla de prueba de 800×600.
- **En tu iPhone:** importar varios NZB + manifest, ver títulos y carátulas,
  reproducir, quitar. Solo con contenido tuyo o con derechos.

## Cómo subirlo (web de GitHub, una sola vez)
1. Descomprime `zanzibarr-subir-a-github.zip`. Dentro hay `.github`, `ios`,
   `lib` y `test` con solo los archivos cambiados.
2. En tu fork, en la **raíz** del repo: **Add file → Upload files**.
3. Arrastra **las cuatro carpetas** a la zona de subida (GitHub respeta las
   rutas y sustituye los archivos existentes) → **Commit changes**.
4. Actions → **iOS build (Fixed)** → **Run workflow**. Mira que el trabajo
   **checks** salga en verde y descarga el artefacto del trabajo **build**.

También está `ZANZIBARR_CAMBIOS.patch` (todos los cambios frente al original)
por si prefieres `git apply`.

---

# Mejora 3 — Películas y series separadas

- La biblioteca tiene dos pestañas: **Películas** y **Series**. Los capítulos
  (`01x04 - …` de Reborn o `S01E04` de nombres tipo escena) ya no salen
  sueltos: se agrupan en una carta por serie y, al tocarla, se ven sus
  capítulos ordenados por temporada, con sinopsis y carátula.
- Los capítulos de Reborn no llevan el nombre de la serie; se agrupan por su
  `[tmdbid=…]` y el nombre y la carátula salen de TMDB (nuevo
  `MetadataService.lookupById`). Las películas también usan su `tmdbid`
  cuando lo traen, así la carátula acierta siempre, en el idioma de la app.
- El botón ⟳ vuelve a leer la clave de TMDB (antes había que salir y entrar).
- Probado en Windows con Flutter 3.44.6: `flutter analyze` limpio, 13 tests
  de la biblioteca y 1 test de pantalla (pestañas → serie → capítulo) en
  verde. Con los 271 manifests reales: 144 películas y 130 capítulos en 104
  series, todos con tmdbid. La suite completa solo tiene los 8 fallos de
  entorno que ya existían en el código original.
