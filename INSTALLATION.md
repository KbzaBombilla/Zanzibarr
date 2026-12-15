# INSTALLATION — Entorno, compilación, instalación y reversión

## Herramientas usadas en esta auditoría (Windows)

| Herramienta | Versión | Para qué |
|---|---|---|
| Flutter SDK | 3.44.6 (Dart 3.12.2), mismo que CI | `flutter analyze`, `flutter test`, `dart format`, `dart fix` |
| Google Chrome (headless) | ya instalado | capturas de los prototipos |
| Pillow (Python, `pip --user`) | 13.0.0 | recortar capturas a 440×956 |
| Rust/cargo | ya instalado | `cargo test` del motor |

Notas de Windows: `flutter pub get` exige *Modo desarrollador* (enlaces simbólicos para plugins). No se ha activado; se usó `dart pub get` y `flutter analyze/test --no-pub`. `cargo` necesita un directorio de destino corto (`CARGO_TARGET_DIR=C:/…/zz-target`) por el límite de 260 caracteres.

## Verificación local

```powershell
flutter analyze --no-pub lib test
flutter test --no-pub
$env:ZANZIBARR_BENCH=1; flutter test --no-pub test/perf/
```

## Compilar el IPA sin firmar

GitHub → Actions → **iOS build (Fixed)** → *Run workflow* sobre la rama `audit/optimizacion-y-rediseno`. Descarga el artefacto `Zanzibarr-iOS-Fixed.ipa` e instálalo con Sideloadly **con el mismo Apple ID y sin borrar la app** para conservar los datos. No se ha cambiado el bundle ID ni la firma.

Comprobación tras actualizar (manual, en el iPhone): la biblioteca aparece al instante; «Seguir viendo» conserva entradas y fotogramas; favoritos, papelera (Restaurar) y ajustes siguen presentes.

## Enviar a Marea TV (LG webOS)

La tele reproduce desde Usenet con su propia cuenta; el iPhone solo le pasa el NZB y el minuto, y hace de mando.

1. **Comprueba la versión de webOS** de la tele (Ajustes → General → Información del TV / Acerca de). El paquete actual se compila para **webOS 26** (Re:New+). En versiones anteriores puede no instalarse.
2. **Activa el modo desarrollador** en la tele: instala la app *Developer Mode* desde la tienda de LG, inicia sesión con una cuenta de desarrollador de LG (gratuita), activa *Dev Mode Status* y reinicia la tele. LG caduca esta sesión pasado un tiempo; la app *Developer Mode* permite ampliarla.
3. **Instala el IPK** (`zanzibarr-webos26-arm.ipk`, del workflow *TV build*) desde el PC, con la tele y el PC en la misma red y la CLI de webOS (`npm install -g @webos-tools/cli`):
   - `ares-setup-device` (añade la tele con la IP y la clave que muestra *Developer Mode*)
   - `ares-install --device <nombre> zanzibarr-webos26-arm.ipk`
4. **Configura en la tele** tu proveedor de Usenet (y TMDB si quieres carátulas) en Ajustes. Las contraseñas se guardan solo en la tele.
5. **Empareja**: deja Marea abierta en la tele, y en el iPhone abre una película → *Enviar a la TV*. Elige la tele y escribe el código de 6 cifras que aparece en pantalla. Solo hace falta una vez.

**Sin indexador:** en el iPhone, *Gestionar biblioteca → Copiar biblioteca a la tele* pasa todos tus NZB a la tele de una vez, para elegir allí sin el móvil. Repetirlo solo envía lo nuevo.

Si el iPhone no la encuentra: misma Wi-Fi (no la de invitados), permiso de *Red local* para Marea en Ajustes de iOS, o escribe la IP de la tele en *Introducir la IP de la tele*. Puerto usado: TCP 47820.

## Recuperación y reversión

- Estado inicial guardado en el tag `baseline/pre-audit-2026-12-14` (= `70f22e7`, `main` intacto).
- Revertir todo: `git checkout main` (no se ha publicado nada en `main`).
- Revertir un cambio concreto: `git revert <commit>` en la rama de trabajo (`git log --oneline baseline/pre-audit-2026-12-14..`).
- Datos del usuario: los formatos existentes no cambian. Archivos nuevos y prescindibles: `catalog_snapshot_v1.json` (se regenera), claves estables de miniaturas (las antiguas se siguen leyendo). Volver a la versión anterior de la app no pierde datos; solo ignora esos archivos nuevos.
- `favorites.json` corrupto: se conserva como `favorites.json.corrupt-<fecha>` para recuperarlo a mano.
