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

Necesitás [KOReader](https://github.com/koreader/koreader) ya instalado, y una cuenta gratuita de [Hardcover](https://hardcover.app) si querés sugerencias, tus listas y enviar tu progreso. Sin cuenta, tu biblioteca y tu progreso funcionan igual.

1. Descargá **`tapadura.koplugin.zip`** de la [última versión](https://github.com/sandyeveliz/tapadura.koplugin/releases/latest) y descomprimilo. Te queda una carpeta llamada `tapadura.koplugin`.
2. Conectá el lector a la computadora y copiá esa carpeta entera dentro de la carpeta `plugins` de KOReader:

   | Lector | Carpeta |
   |---|---|
   | Kindle | `koreader/plugins/` |
   | Kobo | `.adds/koreader/plugins/` (carpeta oculta) |
   | PocketBook | `applications/koreader/plugins/` |
   | Android | `koreader/plugins/` |

   Tiene que quedar así: `koreader/plugins/tapadura.koplugin/main.lua`.
3. Poné tu clave de Hardcover, como se explica abajo.
4. Expulsá el lector y reiniciá KOReader. Tapadura se abre sola.
5. En Descubrir, tocá **Vincular mi biblioteca**. Tarda unos dos segundos por libro y podés seguir leyendo mientras tanto.

### Tu clave de Hardcover

Cada persona usa la suya. La sacás de [hardcover.app/account/api](https://hardcover.app/account/api). Necesita leer el catálogo y tu biblioteca, y escribir en tu biblioteca. No uses una con permiso `all`: esa puede borrar tu cuenta.

Después elegí una forma:

- **Desde la computadora (más fácil, no hay que escribir en el lector).** Dentro de `tapadura.koplugin`, renombrá `tapadura_config.example.lua` a `tapadura_config.lua`, abrilo con cualquier editor de texto y poné la clave entre las comillas:

  ```lua
  return {
      token = "tu clave acá",
  }
  ```

  En Windows, activá antes *Ver → Extensiones de nombre de archivo*, para que no quede como `.lua.txt`.
- **En el lector.** Entrá a **Descubrir → Conectar mi cuenta** y escribí o pegá la clave.

Si hacés las dos, se usa la que escribiste en el lector.

La clave se guarda como texto común en tu lector y solo se envía a Hardcover. Nunca compartas `tapadura_config.lua` ni `koreader/settings/tapadura.lua`. Si alguna vez se filtra, borrala en esa misma página de Hardcover y creá otra.

### Actualizar

Copiá la carpeta `tapadura.koplugin` nueva encima de la anterior y aceptá reemplazar. No borres antes la vieja si tu clave está en `tapadura_config.lua`. Tus vínculos, favoritos y metas se guardan en otro lado.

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

[Apache 2.0](LICENSE). Copyright 2026 Sandy Veliz · [sandyveliz.vercel.app](https://sandyveliz.vercel.app)
