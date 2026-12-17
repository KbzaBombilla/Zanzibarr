# TEST_REPORT (2026-12-14)

Entorno: Windows 11, Flutter 3.44.6 / Dart 3.12.2, Rust estable. `flutter pub get` requiere el Modo de desarrollador de Windows (no activado; no se cambió la configuración del sistema): se usó `dart pub get` y `--no-pub`.

## Resultados

| Comprobación | Versión inicial | Rama de auditoría |
|---|---|---|
| `flutter analyze lib test` | 15 avisos `info` | **Sin incidencias** |
| `flutter test` | 382 pasan · 11 fallan | **445 pasan · 8 fallan** (solo los 8 de entorno), con título limpio y pantalla de carga del reproductor (7 en `display_title_test.dart`), selector de versiones (8 en `version_info_test.dart`) y tráilers en castellano (8 en `castilian_trailer_test.dart`); antes 422, tras la fase 2 de Marea, M7/M9/B1/B2, los filtros rápidos, Enviar a Marea TV (10 pruebas en `remote_tv_test.dart` y `send_to_tv_flow_test.dart`, con servidor HTTP real en local) y Copiar biblioteca a la tele (4 en `library_sync_test.dart`) |
| `cargo test` (motor Rust, sin cambios) | — | 350 pasan · 0 fallan |
| `cargo clippy` | — | **No ejecutado** |
| Compilación iOS / IPA | — | **No ejecutada** (requiere macOS; workflow `iOS build (Fixed)`) |
| Prueba en iPhone real | — | **No ejecutada** (bloqueado: dispositivo del usuario) |

### Fallos de entorno (también en la versión inicial, no se tocaron)
- `android_signing_test` ×3, `tv_platform_config_test` ×3: finales de línea CRLF (`core.autocrlf=true`) y falta de `bash`.
- `rust_bridge_test`: necesita la biblioteca nativa compilada para Flutter.
- `screenshots_test`: necesita fuentes de macOS.

### Fallos corregidos respecto a la versión inicial
- `metadata_service_test` (caché negativa) — regresión real, corregida (C2).
- `home_history_test`, `local_library_screen_test` — desactualizados respecto al rediseño previo (A6). No se eliminó ninguna aserción.
- `local_library_screen_test` intermitente en Windows (el desmontaje borraba la carpeta temporal mientras una escritura en segundo plano la tenía abierta): limpieza con reintentos.

### Tests nuevos
- `test/container_paths_test.dart` (12): reubicación de rutas tras cambio de contenedor iOS, historial, instantánea y su corrupción, poda de caché, favoritos corruptos, huella NZB.
- `test/large_library_isolate_test.dart` (2): 2 100 títulos y NZB >64 KB a través de isolates (regresión A7).
- `test/perf/*` (opt-in): ver PERFORMANCE_REPORT.

## Archivos modificados respecto a `baseline/pre-audit-2026-12-14`

Diseño Marea: nuevo `lib/theme/marea_theme.dart`; `lib/l10n/*` (`appTitle`), `ios/Runner/Info.plist`, `macos/Runner/Info.plist`, `android/app/src/main/AndroidManifest.xml` (nombre visible), iconos en `ios/…/AppIcon.appiconset`, `macos/…/AppIcon.appiconset`, `android/…/mipmap-*`; `test/screenshots_test.dart`, nuevo `test/marea_screenshots_test.dart`.
Código: `lib/app_shell.dart`, `lib/main.dart`, `lib/library/local_library.dart`, `lib/library/local_library_screen.dart`, `lib/metadata/metadata_service.dart`, `lib/player/playback_history.dart`, `lib/player/player_screen.dart`, `lib/search/search_screen.dart`; nuevos `lib/storage/container_paths.dart`, `lib/storage/off_thread.dart`.
Tests: `test/home_history_test.dart`, `test/local_library_screen_test.dart`; nuevos `test/container_paths_test.dart`, `test/large_library_isolate_test.dart`, `test/perf/library_scale_benchmark_test.dart`, `test/perf/snapshot_benchmark_test.dart`.
Otros: `pubspec.lock` (crypto/xml marcados como dependencia directa, ya declarados en `pubspec.yaml`), documentación `*.md`, `design_previews/`.

## Cómo volver atrás
- Todo está en la rama `audit/optimizacion-y-rediseno`; `main` no se ha tocado.
- Estado inicial exacto: `git checkout baseline/pre-audit-2026-12-14`.
- Deshacer un commit concreto: `git revert <hash>`.
- Datos del usuario: los cambios solo añaden archivos (`catalog_snapshot_v1.json`, copias `*.corrupt-<ts>`) y reescriben rutas cuando el destino existe; nada se borra. Volver a la versión anterior ignora esos archivos.
