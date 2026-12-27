-- Texts: English in the code, Spanish here. Follows KOReader's language, or the plugin's option.
local Store = require("tapadura/store")
local es = {
    ["Home, library and reading progress, backed by Hardcover. Works offline."] = "Inicio, biblioteca y progreso de lectura, con Hardcover detrás. Funciona sin internet.",
    ["Home"] = "Inicio", ["Favorites"] = "Favoritos", ["Library"] = "Biblioteca", ["Discover"] = "Descubrir", ["Progress"] = "Progreso",
    ["Reading"] = "Leyendo", ["Keep reading"] = "Seguir leyendo", ["Also started"] = "También empezaste", ["To read next"] = "Para leer después",
    ["your Hardcover list"] = "tu lista de Hardcover", ["Next in your series"] = "Siguen en tus sagas",
    ["Today: %1 of %2 pages"] = "Hoy: %1 de %2 páginas", ["Page %1 of %2 (%3)"] = "Página %1 de %2 (%3)", ["%1 of %2"] = "%1 de %2",
    ["Book %1 of %2"] = "Libro %1 de %2", ["Series: %1"] = "Saga: %1", ["Next: %1"] = "Sigue: %1",
    ["You have it"] = "Lo tenés", ["Have"] = "Tenés", ["Missing"] = "Te falta", ["Out in %1"] = "Sale en %1", ["Not started"] = "Sin empezar", ["Read"] = "Leído", ["Paused"] = "En pausa",
    ["After %1"] = "Sigue al %1", ["First of %1"] = "Primero de %1", ["Next"] = "Sigue",
    ["Universes"] = "Universos", ["Series"] = "Sagas", ["Loose"] = "Sueltos", ["All"] = "Todos",
    ["%1 books"] = "%1 libros", ["1 book"] = "1 libro", ["%1 books, none read"] = "%1 libros, ninguno leído", ["%1 books, %2 read"] = "%1 libros, %2 leídos",
    ["have %1 of %2"] = "tenés %1 de %2", ["%1 of %2, %3 missing"] = "%1 de %2, faltan %3", ["%1 of %2, 1 missing"] = "%1 de %2, falta 1", ["%1 of %2 read"] = "%1 de %2 leídos", ["Standalone"] = "Novelas sueltas",
    ["Similar to %1"] = "Similares a %1", ["Complete your series"] = "Completá tus sagas", ["Not in your library: %1"] = "No tenés: %1", ["From %1"] = "De %1", ["series you don't have"] = "sagas que no tenés",
    ["Open"] = "Abrir", ["Information"] = "Ver información", ["Add to favorites"] = "Agregar a Favoritos", ["Remove from favorites"] = "Sacar de Favoritos",
    ["Mark as read"] = "Marcar como leído", ["Mark as not read"] = "Marcar como no leído", ["Rate"] = "Puntuar", ["See its series or universe"] = "Ver su saga o universo", ["Link with Hardcover"] = "Vincular con Hardcover", ["Change Hardcover link"] = "Cambiar vínculo con Hardcover",
    ["Link one of my files"] = "Asociar un archivo de mi carpeta", ["I want to read it"] = "Quiero leerlo", ["Remove from my list"] = "Sacar de Quiero leer", ["On your list"] = "En tu lista", ["Not interested"] = "No me interesa",
    ["Want the %1 missing"] = "Quiero los %1 que faltan", ["Want the missing one"] = "Quiero el que falta", ["Want it"] = "Lo quiero", ["The series"] = "La saga", ["Similar"] = "Similares", ["according to Hardcover"] = "según Hardcover",
    ["Book"] = "Libro", ["You don't have this book."] = "No tenés este libro.", ["What you choose is saved in Hardcover."] = "Lo que elijas se guarda en Hardcover.", ["Saved. It will be sent when you are online."] = "Guardado. Se envía cuando haya conexión.", ["File: %1"] = "Archivo: %1", ["%1 pages"] = "%1 páginas",
    ["Offline"] = "Sin conexión", ["Updated %1"] = "Actualizado %1", ["Updating…"] = "Actualizando…", ["Retry"] = "Reintentar",
    ["You are offline. This is the last thing saved, %1."] = "Estás sin internet. Esto es lo último que se guardó, %1.",
    ["Hardcover is not answering. This is the last thing saved, %1."] = "Hardcover no responde. Esto es lo último que se guardó, %1.",
    ["What you mark now is saved and sent when the connection is back."] = "Lo que marques ahora se guarda y se envía cuando vuelva la conexión.",
    ["Connect Hardcover to discover books"] = "Conectá Hardcover para descubrir libros",
    ["With your account you will see similar books, what is missing in your series and your reading list. Your progress is saved there too.\n\nYour library works the same without it."] = "Con tu cuenta vas a ver similares, lo que falta en tus sagas y tu lista de pendientes. Tu progreso se guarda ahí también.\n\nTu biblioteca funciona igual sin esto.",
    ["Connect my account"] = "Conectar mi cuenta", ["Go to my library"] = "Ir a mi biblioteca",
    ["Hardcover did not accept your key"] = "Hardcover no aceptó tu clave",
    ["It may have expired. Create a new one at hardcover.app/account/api and paste it here."] = "Puede haber vencido. Creá una nueva en hardcover.app/account/api y pegala acá.",
    ["%1 changes are saved. They will be sent as soon as you connect."] = "Hay %1 cambios guardados. Se envían apenas te conectes.",
    ["Paste a new key"] = "Pegar una clave nueva", ["Nothing here yet"] = "Todavía no hay nada acá",
    ["You are offline"] = "Estás sin internet", ["Hardcover is not answering"] = "Hardcover no responde", ["Discover needs a connection the first time. Your library, favorites and progress work as always."] = "Descubrir necesita conexión la primera vez. Tu biblioteca, favoritos y progreso andan como siempre.",
    ["Your books are not linked with Hardcover yet"] = "Tus libros todavía no están vinculados con Hardcover",
    ["Linking them is what makes suggestions possible. It takes about two seconds a book and you can keep reading meanwhile."] = "Vincularlos es lo que permite sugerirte otros. Tarda unos dos segundos por libro y podés seguir leyendo mientras tanto.",
    ["Link my library"] = "Vincular mi biblioteca", ["Linking %1 of %2"] = "Vinculando %1 de %2", ["Stop"] = "Detener", ["Stopped."] = "Detenido.",
    ["Linked: %1. To review: %2."] = "Vinculados: %1. Para revisar: %2.", ["Review %1 books"] = "Revisar %1 libros", ["Which one is it?"] = "¿Cuál es?", ["None of these"] = "Ninguno de estos", ["Search by hand"] = "Buscar a mano", ["To review"] = "Para revisar",
    ["Search"] = "Buscar", ["Book, author or series"] = "Libro, autor o saga", ["In your library"] = "En tu biblioteca", ["In Hardcover"] = "En Hardcover", ["No results"] = "Sin resultados", ["Searching…"] = "Buscando…", ["Cancel"] = "Cancelar", ["Save"] = "Guardar",
    ["To add or remove one, press and hold any book. You can also mark the ones you don't have yet."] = "Para sumar o sacar uno, mantené apretado cualquier libro. También podés marcar los que todavía no tenés.",
    ["No books in %1"] = "No hay libros en %1", ["Copy some to that folder, or choose another one in the file browser."] = "Copiá alguno a esa carpeta, o elegí otra desde el explorador de archivos.", ["Open the file browser"] = "Abrir el explorador de archivos",
    ["Nothing started yet"] = "Todavía no empezaste ninguno", ["Choose one from your library."] = "Elegí uno de tu biblioteca.",
    ["Week"] = "Semana", ["Month"] = "Mes", ["Year"] = "Año", ["You read %1 of %2 days"] = "Leíste %1 de %2 días", ["Pages a day. Your goal is %1, and you met it on %2 days."] = "Páginas por día. Tu meta es %1 y la cumpliste %2 días.", ["Pages a month."] = "Páginas por mes.",
    ["of reading"] = "de lectura", ["pages"] = "páginas", ["your best day"] = "tu mejor día", ["%1 of %2 books in %3"] = "%1 de %2 libros en %3", ["Your yearly goal"] = "Tu meta anual", ["Change goals"] = "Cambiar metas", ["Pages a day"] = "Páginas por día", ["Books a year"] = "Libros por año",
    ["Hardcover up to date."] = "Hardcover al día.", ["Last sent: %1."] = "Último envío: %1.", ["1 change waiting for a connection."] = "1 cambio esperando conexión.", ["%1 changes waiting for a connection."] = "%1 cambios esperando conexión.", ["Without Hardcover: your progress stays on this device."] = "Sin Hardcover: tu progreso queda en este lector.",
    ["Reading look"] = "Aspecto de lectura", ["Same look in every book"] = "Igual en todos los libros", ["This book keeps its own look"] = "Este libro usa su propio aspecto",
    ["What you change here or while reading applies to all of them. A book can keep its own look, from its menu."] = "Lo que cambies acá o mientras leés vale para todos. Un libro puede tener su propio aspecto, desde su menú.",
    ["Ignore the book's line spacing"] = "Ignorar el interlineado del libro", ["Fixes books whose lines overlap."] = "Arregla libros con renglones encimados.",
    ["Font"] = "Tipografía", ["Size"] = "Tamaño", ["Line spacing"] = "Interlineado", ["Side margins"] = "Márgenes a los costados", ["Top and bottom margins"] = "Márgenes arriba y abajo", ["Weight"] = "Grosor", ["Yes"] = "Sí", ["No"] = "No",
    ["Update now"] = "Actualizar ahora", ["Exit KOReader"] = "Salir de KOReader", ["KOReader menu"] = "Menú de KOReader", ["File browser"] = "Explorador de archivos", ["Hardcover account"] = "Cuenta de Hardcover", ["Open Tapadura at startup"] = "Abrir Tapadura al iniciar", ["Send my progress to Hardcover"] = "Enviar mi progreso a Hardcover", ["Back to home"] = "Volver al inicio", ["Show Tapadura"] = "Abrir Tapadura", ["Language"] = "Idioma", ["Automatic"] = "Automático",
    ["Paste your Hardcover key. You get it at hardcover.app/account/api"] = "Pegá tu clave de Hardcover. La sacás de hardcover.app/account/api", ["Key"] = "Clave", ["Remove key"] = "Quitar clave", ["Connected as %1"] = "Conectado como %1", ["Checking the key…"] = "Probando la clave…",
    ["Tapadura did not close properly last time.\n\nJust in case, it was not opened by itself. Your books are here, in the usual file browser."] = "Tapadura se cerró mal la última vez.\n\nPor las dudas no se abrió sola. Tus libros están acá, en el explorador de siempre.", ["Open anyway"] = "Abrir igual", ["Not now"] = "Ahora no",
    ["Tapadura could not be shown. The file browser works as always."] = "No se pudo mostrar Tapadura. El explorador de archivos funciona como siempre.",
    ["Link a file"] = "Asociar archivo", ["Which of these files is it?"] = "¿Cuál de estos archivos es?", ["Choose from a folder"] = "Elegir de una carpeta", ["Linked: %1"] = "Vinculado: %1", ["Title and author match"] = "Coinciden el título y el autor", ["Looks alike"] = "Se parece",
    ["Filter"] = "Filtrar", ["Everything"] = "Todo", ["Unread"] = "Sin leer", ["Being read"] = "Leyendo", ["today at %1"] = "hoy a las %1", ["yesterday at %1"] = "ayer a las %1", ["never"] = "nunca", ["File not found: %1"] = "No está el archivo: %1", ["Another home screen, SimpleUI, is set to open at startup.\n\nUse Tapadura instead? SimpleUI will be turned off. You can turn it on again in Tools, Plugin management."] = "Ya hay otra pantalla de inicio, SimpleUI, que se abre al iniciar.\n\n¿Usar Tapadura en su lugar? SimpleUI se desactiva. Podés volver a activarlo en Herramientas, Administración de plugins.", ["Use Tapadura"] = "Usar Tapadura", ["Reading your library…"] = "Leyendo tu biblioteca…", ["Getting covers and titles: %1 left"] = "Buscando portadas y títulos: faltan %1",
}
local M = {}
function M.spanish()
    local l = Store.opt("language")
    if not l or l == "auto" then l = G_reader_settings:readSetting("language") or os.getenv("LANGUAGE") or "en" end
    return l:sub(1, 2) == "es"
end
return setmetatable(M, { __call = function(_, s, ...)
    local t = M.spanish() and es[s] or s
    if select("#", ...) > 0 then
        local a = { ... }
        t = t:gsub("%%(%d)", function(n) return tostring(a[tonumber(n)] or "") end)
    end
    return t
end })
