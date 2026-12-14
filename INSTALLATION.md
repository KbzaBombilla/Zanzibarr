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

## Recuperación y reversión

- Estado inicial guardado en el tag `baseline/pre-audit-2026-12-14` (= `70f22e7`, `main` intacto).
- Revertir todo: `git checkout main` (no se ha publicado nada en `main`).
- Revertir un cambio concreto: `git revert <commit>` en la rama de trabajo (`git log --oneline baseline/pre-audit-2026-12-14..`).
- Datos del usuario: los formatos existentes no cambian. Archivos nuevos y prescindibles: `catalog_snapshot_v1.json` (se regenera), claves estables de miniaturas (las antiguas se siguen leyendo). Volver a la versión anterior de la app no pierde datos; solo ignora esos archivos nuevos.
- `favorites.json` corrupto: se conserva como `favorites.json.corrupt-<fecha>` para recuperarlo a mano.
