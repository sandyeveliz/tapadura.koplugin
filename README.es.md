# Tapadura

[English](README.md) · **Español**

Pantalla de inicio, biblioteca y progreso de lectura para [KOReader](https://github.com/koreader/koreader), con [Hardcover](https://hardcover.app) como base de datos de libros. Corre dentro de KOReader, así que no está atado a una marca de lector. No es un plugin oficial de Hardcover ni de KOReader.

- **Inicio:** seguir leyendo, lo que también empezaste y tu lista "Quiero leer".
- **Favoritos:** los que marques, tengas el archivo o no.
- **Biblioteca:** por universos, sagas, sueltos o todos, en portadas o en lista.
- **Descubrir:** similares a lo que leés y lo que falta en tus sagas.
- **Progreso:** páginas y tiempo por semana, mes y año, con metas.
- **Aspecto de lectura:** la misma tipografía, tamaño, interlineado y márgenes en todos los libros.

La interfaz está en español y en inglés. Sigue el idioma de KOReader, o lo elegís en *Herramientas → Tapadura → Idioma*.

> Versión temprana. Se usa a diario en un Kindle Paperwhite 5 con KOReader v2026.07.1, y se probó en KOReader de escritorio con cuatro tamaños de pantalla. Si lo probás en otro lector, contá cómo te fue.

## Instalar

1. Descargá este repositorio (**Code → Download ZIP**) y descomprimilo.
2. Renombrá la carpeta a `tapadura.koplugin`, exactamente así, y copiala a `koreader/plugins/`.
3. Reiniciá KOReader.
4. En Descubrir, tocá **Conectar mi cuenta** y pegá tu clave de `hardcover.app/account/api`. También podés copiar `tapadura_config.example.lua` como `tapadura_config.lua` y ponerla ahí.
5. Tocá **Vincular mi biblioteca**. Tarda unos dos segundos por libro.

La clave necesita leer el catálogo y tu biblioteca, y escribir en tu biblioteca. No uses una con permiso `all`: esa puede borrar tu cuenta. La clave se guarda como texto común en tu lector: nunca compartas `tapadura_config.lua` ni `koreader/settings/tapadura.lua`.

Dejá activado CoverBrowser, que viene con KOReader: de ahí salen portadas y títulos.

## Moverse

- Tocá un libro para abrirlo. Mantenelo apretado para ver sus acciones.
- Para volver al inicio desde un libro: menú de KOReader → **☰** → **Volver al inicio**, o el ícono del archivador.
- Desde el explorador de archivos, la casita te trae de vuelta.

## Sin internet

La biblioteca, los favoritos, el progreso y la lectura no usan la red. Lo de Hardcover se muestra como quedó la última vez, y se pide en un proceso aparte que no frena la pantalla. Tapadura no enciende el Wi-Fi sola.

Tu progreso se anota al cerrar un libro, al terminarlo y al dormir el lector. Si no hay conexión, espera en `settings/tapadura_queue.lua` y sale después.

Si Tapadura fallara al abrir, la vez siguiente no se abre sola y te deja en el explorador de archivos. También se puede apagar en *Herramientas → Tapadura → Abrir Tapadura al iniciar*.

## Colaborar

Los [issues](https://github.com/sandyeveliz/tapadura.koplugin/issues) están abiertos a cualquiera: errores, ideas y pruebas en otros lectores, en español o en inglés. Los cambios de código van por pull request desde un fork; a `main` solo sube el autor. **Sacá tu clave de Hardcover de cualquier registro o archivo que adjuntes.**

La guía de archivos y las comprobaciones están en el [README en inglés](README.md#contributing).

## Licencia

[Apache 2.0](LICENSE). Copyright 2026 Sandy Veliz · [sandyveliz.com](https://www.sandyveliz.com)
