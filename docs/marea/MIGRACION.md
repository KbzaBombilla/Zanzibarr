# Migración de Marea

El repositorio de origen es KbzaBombilla/Zanzibarr. Esta rama de presentación parte de main y no cambia códigos de aplicación, identificadores, Cloudflare ni configuraciones de compilación.

Antes de trasladar: comprobar que el destino sigue privado y vacío, desactivar Actions temporalmente en el destino, clonar el origen con git --mirror y trasladar las ramas y etiquetas manteniendo sus commits. La rama de presentación será main en el nuevo repositorio. No usar push --mirror contra el original. 

GitHub no copia configuraciones, secretos, variables, reglas de protección, releases, artefactos de Actions ni despliegues de servicios. Revisar los workflows heredados (incluidas las referencias de publicación y actualización) antes de activar Actions. No desplegar Workers ni cambiar URLs existentes durante la migración. No trasladar credenciales de ninguna manera desde archivos de configuración locales.

Mantener las ramas TV y desktop separadas hasta que sus integraciones estén aprobadas. Los datos del catálogo, el progreso y las cuentas no se migran con Git: son servicios independientes.
