<p align="center"><img src="docs/marea/tv-banner-640x360.webp" alt="Marea — identidad oficial" width="640"></p>

<h1 align="center">Marea</h1>
<p align="center"><strong>Tu biblioteca audiovisual personal, organizada y sincronizada.</strong></p>
<p align="center">
  <img src="https://img.shields.io/badge/Flutter-Interface-02569B?logo=flutter" alt="Flutter">
  <img src="https://img.shields.io/badge/Rust-Motor-de%20streaming-orange?logo=rust" alt="Rust">
  <img src="https://img.shields.io/badge/Cloudflare-R2%20%2B%20D1-F38020?logo=cloudflare" alt="Cloudflare">
  <img src="https://img.shields.io/badge/Licencia-MIT-42bfb3" alt="Licencia MIT">
</p>
<p align="center"><a href="#descargas">Descargas</a> · <a href="#experiencia-marea">Características</a> · <a href="#instalación-y-configuración">Configuración</a> · <a href="#desarrollo">Desarrollo</a></p>

---

Marea es una aplicación de biblioteca multimedia privada. Organiza los NZB de contenido propio o autorizado, consulta metadatos de TMDB y reproduce mediante un proveedor Usenet configurado por el usuario. No incluye películas, series, archivos NZB de terceros ni una suscripción a un proveedor.

## Experiencia Marea

| Biblioteca y descubrimiento | Reproducción |
| --- | --- |
| Catálogo de películas y series con fichas, carátulas y temporadas. | Motor Rust con lectura de segmentos y búsqueda temporal. |
| Inicio Cinematic E en iOS: destacados, seguir viendo y recién añadidas. | Selector simplificado de calidades reconocidas; alternativas agrupadas. |
| Grandes universos cinematográficos con orden de visionado y progreso. | Control de audio, subtítulos, HDR y decodificación según dispositivo. |
| Rankings de popularidad TMDB y valoraciones del catálogo. | Siguiente episodio y progreso de capítulos; salto de intro sujeto a marcadores fiables. |
| Mi lista, favoritos y perfiles de visionado. | Continuidad del historial por perfil y sincronización compatible con el servicio de cuentas. |

La popularidad TMDB es una señal de tendencia, no una medición de reproducciones reales en Marea. El catálogo Cloud almacena índices NZB y metadatos, no los vídeos.

## Diseño

### Identidad visual

<p align="center"><img src="docs/marea/marea-icon-1024.webp" alt="Icono oficial Marea" width="180"></p>
<p align="center"><img src="docs/marea/tamanos.webp" alt="Prueba visual del icono a distintos tamaños" width="850"></p>

Logotipo, banner y prueba de escalas facilitados por el propietario; los originales se conservan sin modificación. El icono de los paquetes instalables no se modifica en este cambio documental.

### iOS · Perfiles

<p align="center"><img src="docs/marea/profile-concepts.jpg" alt="Propuestas de perfiles Marea, diseño A elegido" width="950"></p>

*Propuestas visuales de diseño; se eligió A. No son capturas de la compilación instalada. La implementación final incorpora el tema y el flujo de perfiles del proyecto.*

### TV · Cinematic A

<p align="center"><img src="docs/marea/tv-concepts.jpg" alt="Propuestas de interfaz televisiva Marea, diseño A elegido" width="950"></p>

*Propuestas de diseño con títulos ficticios; A es la dirección aprobada para TV. Su implementación vive en la rama de TV indicada más abajo. Las capturas reales de iOS, TV y escritorio se incorporarán tras validarlas en dispositivos.*

## Descargas

[Ver compilaciones de Marea](https://github.com/KbzaBombilla/Marea/actions) · [Versiones de Marea](https://github.com/KbzaBombilla/Marea/releases)

| Plataforma | Paquete | Rama de referencia |
| --- | --- | --- |
| iPhone / iPad | IPA sin firmar (instalación de desarrollo) | `main` |
| LG webOS | IPK de desarrollo, sujeto a compatibilidad del modelo | `dev/tv-cinematic-a-ipk` |
| Windows | ZIP / ejecutable según compilación | `codex/marea-desktop` |
| macOS | Paquete de escritorio según compilación | `codex/marea-desktop` |

Los paquetes de desarrollo se descargan del apartado **Artifacts** de una ejecución correcta de Actions; pueden caducar. La existencia de una rama no significa que exista un paquete descargable ni que se haya validado en un dispositivo. No se han publicado nuevas versiones durante la preparación de este repositorio.

[Compilaciones históricas en el repositorio de procedencia](https://github.com/KbzaBombilla/Zanzibarr/actions) (requiere acceso).

## Instalación y configuración

1. **iOS:** extrae el IPA del ZIP de una compilación correcta y fírmalo con tu método de instalación de desarrollo, por ejemplo Sideloadly.
2. **LG webOS:** habilita Developer Mode en el televisor y utiliza el IPK compatible con su versión. Consulta la [guía de compilación TV](docs/BUILDING.tv.md).
3. **Escritorio:** descarga el paquete compatible con tu sistema y extrae su contenido.
4. Abre Marea e inicia sesión si tu compilación usa el servicio de cuentas. Las cuentas nuevas requieren aprobación.
5. Configura tu biblioteca Cloud o tus NZB locales y tu proveedor Usenet. Usa el enlace de dispositivo por código cuando esté disponible.
6. Selecciona tu perfil y prueba la reproducción de un título de tu biblioteca.

No introduzcas tokens, claves de Cloudflare ni contraseñas en archivos de GitHub, capturas, issues o el README.

## Arquitectura

```mermaid
flowchart LR
  A["Marea · Flutter"] --> B["Catálogo y perfiles"]
  B --> C["TMDB · metadatos"]
  B --> D["Cloudflare R2 · índice NZB"]
  B --> E["Workers / D1 · cuentas"]
  A --> F["Motor Rust · NNTP"]
  F --> G["Proveedor Usenet"]
  F --> H["Reproductor nativo"]
```

- **Flutter**: interfaz, catálogo, perfiles y controles.
- **Rust**: interpretación NZB, conexiones NNTP, decodificación y transmisión.
- **Cloudflare**: servicios independientes para catálogo y cuentas; configuración propia.
- **Reborn Individual**: gestor de transferencias y catálogo Cloud en otro repositorio. Marea no sustituye su cola de trabajo.

## Desarrollo

El proyecto deriva de Zanzibarr. Se mantienen los identificadores internos de compatibilidad para evitar romper instalaciones y almacenamiento. El rediseño de TV y el de escritorio conservan sus ramas; su integración requiere pruebas específicas.

```bash
git clone https://github.com/KbzaBombilla/Marea.git
cd Marea
flutter pub get
flutter gen-l10n
flutter analyze lib test
flutter test
cd rust
cargo test
cargo clippy --all-targets -- -D warnings
```

- [Guía de TV](docs/BUILDING.tv.md)
- [Guía de Android](docs/BUILDING.android.md)
- [Guía de Linux](docs/BUILDING.linux.md)
- [Contexto técnico e historial](AGENTS.md)
- [Documentación original de Zanzibarr](docs/marea/UPSTREAM-README.md)
- [Migración de repositorio](docs/marea/MIGRACION.md)

**Validación pendiente:** dispositivos físicos, revisión de la configuración de CI del nuevo repositorio y unificación de ramas por plataforma. Los resultados históricos de pruebas no sustituyen una nueva compilación de Marea.

## Licencia y créditos

Marea conserva la [licencia MIT](LICENSE) de [Zanzibarr](https://github.com/envermeister/zanzibarr), copyright © 2026 Enver Anil Karakoc, y las licencias respectivas de sus dependencias. Se reconoce y agradece su trabajo original. Marea es un desarrollo derivado independiente, no una distribución oficial de Zanzibarr.

Utiliza únicamente contenido del que dispongas de autorización y respeta las condiciones de tu proveedor.
