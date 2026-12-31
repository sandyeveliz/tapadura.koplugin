# Tapadura

[English](README.md) · **Español**

**Tus libros por universos y sagas, con los tomos que te faltan.** Tapadura es una pantalla de inicio, biblioteca y registro de lectura para [KOReader](https://github.com/koreader/koreader). Usa [Hardcover](https://hardcover.app) para saber qué libros existen, y sigue funcionando sin internet.

<p align="center">
  <img src="docs/es/home.png" width="19%" alt="Inicio: el libro que estás leyendo, lo que sigue en tu ruta y sugerencias">
  <img src="docs/es/path.png" width="19%" alt="Mi ruta: los libros que siguen, en tu orden">
  <img src="docs/es/library.png" width="19%" alt="Biblioteca por título, con el abecedario al costado">
  <img src="docs/es/book.png" width="19%" alt="La ficha de un libro que falta, con el botón para copiar título y autor">
  <img src="docs/es/progress.png" width="19%" alt="Progreso: hoy, tus metas y el mes">
</p>

<details>
<summary>Verlo en movimiento</summary>
<p align="center"><img src="docs/es/tour.gif" width="370" alt="Del inicio a tu ruta, el orden de lectura del Cosmere, la biblioteca, un libro que no tenés, tus metas y una en detalle"></p>
</details>

## Qué tiene de distinto

- **Universos, no solo sagas.** Mistborn, Stormlight y Elantris aparecen juntas en Cosmere, cada una con su propio orden.
- **Ves los huecos.** Los libros que no tenés aparecen en su lugar con borde punteado: *3 · Te falta*. Los sumás a tu lista de Hardcover, o les asociás un archivo cuando lo consigas.
- **Primero lo local.** La pantalla nunca espera a la red. Lo último que dijo Hardcover queda en el lector, y tu progreso se envía cuando vuelve la conexión.

También tiene:

- **Inicio:** seguir leyendo, lo que sigue en tu ruta y sugerencias que dicen por qué aparecen.
- **Mi ruta:** lo que querés leer después, en tu orden, mezclando sagas y libros que todavía no tenés. Seguí una saga o un universo por publicación, o anotá tu propio orden de lectura.
- **Descubrir:** similares a lo que leés y lo que completaría tus sagas.
- **Progreso:** metas para terminar un libro en una fecha, para los libros del año y para cada día. Te dice cuántas páginas por día hacen falta y se ajusta según lo que leas, o no leas. Estadísticas por semana, mes y año.
- **Aspecto de lectura:** la misma tipografía, tamaño, interlineado y márgenes en todos los libros.

> **Versión temprana, busco quien la pruebe.** Solo lo probé en un lector, un Kindle Paperwhite 5. Si tenés un Kobo, un PocketBook o un Android, [contame cómo te fue](https://github.com/sandyeveliz/tapadura.koplugin/issues). No es un plugin oficial de Hardcover ni de KOReader.

<sub>Las capturas son de KOReader de escritorio con una biblioteca de muestra: las portadas se dibujaron para esta página y los datos de lectura son inventados.</sub>

## Compatibilidad

| | Estado |
|---|---|
| Kindle Paperwhite 5 | Usado en el lector, KOReader v2026.07.1 |
| Linux de escritorio | Probado con KOReader v2026.07.1 en 600x800, 1236x1648, 1080x2340 y 1872x1404 |
| Kobo, PocketBook, Android, otros Kindle | Todavía sin probar en un lector |

- **KOReader:** la v2026.07.1 es la única versión probada.
- **Controles:** pensado para pantalla táctil. También funciona con botones y flechas, probado solo en escritorio.
- **Otros plugins:** Explorador de portadas (Cover browser) y Estadísticas de lectura, los dos incluidos en KOReader. Del primero salen portadas y títulos; del segundo, la pantalla Progreso.
- **Idioma:** español e inglés. Sigue el de KOReader, o lo elegís en *Herramientas → Tapadura → Idioma*.
- **Red:** opcional. Hace falta una cuenta de Hardcover para los libros que faltan, las sugerencias, las listas y el envío del progreso.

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

Copiá la carpeta `tapadura.koplugin` nueva encima de la anterior y aceptá reemplazar. No borres antes la vieja si tu clave está en `tapadura_config.lua`. Tus vínculos, tu ruta, tus órdenes de lectura y tus metas se guardan en otro lado.

Dejá activado CoverBrowser, que viene con KOReader: de ahí salen portadas y títulos.

## Moverse

- Tocá un libro para abrirlo. Mantenelo apretado para ver su ficha: por dónde vas, cuánto te queda, por qué aparece y qué podés hacer. Si no lo tenés, copia el título y el autor, para pegarlos en cualquier campo de texto de KOReader.
- La biblioteca va de la A a la Z por universo, saga, autor o título. Tocá una letra a la derecha para saltar a ella, y usá el filtro para ver los sin leer, las sagas con tomos que faltan o los favoritos.
- Para volver al inicio desde un libro: menú de KOReader → **☰** → **Volver al inicio**, o el ícono del archivador.
- Desde el explorador de archivos, la casita te trae de vuelta.
- Para volver al inicio con un gesto: en KOReader, *Configuración → Toques y gestos → Configurador de gestos*, elegí uno y marcá *General → Abrir Tapadura*. También anda mientras leés.

## Sin internet

La biblioteca, tu ruta, las metas, el progreso y la lectura no usan la red. Lo de Hardcover se muestra como quedó la última vez, y se pide en un proceso aparte que no frena la pantalla. Tapadura no enciende el Wi-Fi sola.

Tu progreso se anota al cerrar un libro, al terminarlo y al dormir el lector. Si no hay conexión, espera en `settings/tapadura_queue.lua` y sale después.

Si Tapadura fallara al abrir, la vez siguiente no se abre sola y te deja en el explorador de archivos. También se puede apagar en *Herramientas → Tapadura → Abrir Tapadura al iniciar*.

## Colaborar

Los [issues](https://github.com/sandyeveliz/tapadura.koplugin/issues) están abiertos a cualquiera: errores, ideas y pruebas en otros lectores, en español o en inglés. Los cambios de código van por pull request desde un fork; a `main` solo sube el autor. **Sacá tu clave de Hardcover de cualquier registro o archivo que adjuntes.**

La guía de archivos y las comprobaciones están en el [README en inglés](README.md#contributing).

## Licencia

[Apache 2.0](LICENSE). Copyright 2026 Sandy Veliz · [sandyveliz.vercel.app](https://sandyveliz.vercel.app)
