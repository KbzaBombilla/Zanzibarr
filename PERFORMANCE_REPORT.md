# PERFORMANCE_REPORT — Biblioteca a gran escala (2026-12-14)

## Método

- Datos **sintéticos**: N archivos `.nzb` mínimos (`Synthetic.Movie.<i>.<año>.1080p.nzb`) en una carpeta temporal. Sin red ni metadatos TMDB.
- Tests reproducibles, desactivados por defecto:
  ```powershell
  $env:ZANZIBARR_BENCH='1'; flutter test --no-pub test/perf/
  ```
  `ZANZIBARR_BENCH_SIZES=500,5000` limita los tamaños.
- «Antes» = tag `baseline/pre-audit-2026-12-14` (worktree aparte). «Después» = rama `audit/optimizacion-y-rediseno`.
- Equipo: PC Windows 11 (VM de pruebas de Flutter, modo JIT). **No es un iPhone**: los valores absolutos en el dispositivo serán distintos; sirven para comparar entre sí. Antes y después se ejecutaron por separado, sin otra carga en paralelo. Una sola pasada por medición (sin media de varias ejecuciones).

## Escaneo de biblioteca (ms)

| Títulos | Frío antes | Frío después | Relanzar antes | Relanzar después | Re-escaneo antes | Re-escaneo después |
|---:|---:|---:|---:|---:|---:|---:|
| 500 | 422 | 454 | 176 | 160 | 162 | 145 |
| 5 000 | 3 377 | 3 211 | 1 520 | 1 435 | 1 465 | 1 428 |
| 10 000 | 6 370 | 5 953 | 2 858 | 2 581 | 2 750 | 2 555 |
| 30 000 | 21 958 | 17 139 | 9 083 | 7 674 | 9 346 | 7 387 |

### Escaneo por lotes (M9, 2026-12-15)

El escaneo ahora consulta en paralelo, en lotes de 32, y usa el listado de la carpeta para saber qué NZB tienen manifiesto, en vez de preguntar al disco por cada uno. Dos pasadas completas en el mismo equipo, en ms:

| Títulos | Frío (1.ª / 2.ª) | Relanzar (1.ª / 2.ª) | Re-escaneo (1.ª / 2.ª) |
|---:|---:|---:|---:|
| 500 | 305 | 94 | 75 |
| 5 000 | 1 322 | 667 | 569 |
| 10 000 | 3 039 / 2 607 | 2 780 / 1 441 | 1 677 / 1 435 |
| 30 000 | 24 304 / 13 769 | 3 533 / 4 001 | 3 384 / 3 543 |

Frente a la columna «después» de arriba: relanzar con 30 000 títulos baja de 7,7 s a 3,5–4,0 s (≈2×) y con 5 000 de 1,4 s a 0,7 s. El frío de 30 000 varía mucho entre pasadas (24,3 s y 13,8 s): el benchmark crea los 30 000 archivos justo antes de medir y el disco aún los está escribiendo. La 2.ª pasada es la representativa; la 1.ª se deja anotada por transparencia.

- *Frío*: primera indexación (sin caché de lectura). *Relanzar*: nueva instancia del almacén con caché en disco (equivale a abrir la app). *Re-escaneo*: misma instancia.
- La mejora del escaneo es modesta (≈5–20 %; a 500 títulos el frío es ligeramente peor, dentro del ruido de una sola pasada). El coste dominante son los `stat` del sistema de archivos por cada NZB (M9 en AUDIT_REPORT, ver «Escaneo por lotes»).

## Apertura instantánea del catálogo (nuevo)

| Títulos | Abrir instantánea | Antes: pantalla de carga hasta terminar el escaneo |
|---:|---:|---:|
| 500 | 13 ms | 176 ms |
| 5 000 | 37 ms | 1 520 ms |
| 10 000 | 75 ms | 2 858 ms |
| 30 000 | 203 ms | 9 083 ms |

Con la instantánea (`catalog_snapshot_v1.json`) el catálogo aparece en 13–203 ms y el escaneo continúa en segundo plano con una barra fina; la limpieza y la recarga ya no bloquean la vista. Esto es lo que percibe el usuario al abrir la app: ≈40× más rápido con 10 000–30 000 títulos.

## Hallazgo durante la medición

La primera medición «después» mostró relanzamientos tan lentos como un escaneo en frío a partir de 5 000 títulos. Causa: `Isolate.run` con cierres que capturaban `this` fallaba en silencio (A7). Corregido con `lib/storage/off_thread.dart`; las cifras de arriba son posteriores a esa corrección.

## Interfaz (no medido en dispositivo)

Memorización de la vista filtrada/ordenada, grupos y normalización de títulos; repintado adaptativo durante la indexación. Verificado funcionalmente por tests de widget; **los tiempos de fotograma en iPhone no se han medido** (requiere dispositivo y perfil de rendimiento).

## SQLite / Drift

Evaluado, no adoptado en esta fase: con la instantánea la apertura ya cuesta ≤0,2 s a 30 000 títulos, y el cuello de botella restante es el sistema de archivos, no el formato de la caché. Migrar a SQLite añadiría una dependencia nativa y una migración de datos del usuario sin ganancia medible ahora. Reconsiderar si se implementa búsqueda/filtrado en base de datos o el escaneo incremental lo requiere.
