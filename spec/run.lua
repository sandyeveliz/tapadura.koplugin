-- Pure logic, no KOReader needed: luajit spec/run.lua
package.path = "./?.lua;" .. package.path
local text, Match, Groups = require("tapadura/text"), require("tapadura/match"), require("tapadura/groups")
local n, bad = 0, 0
local function eq(a, b, what)
    n = n + 1
    if a ~= b then bad = bad + 1; print("FAIL " .. what .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
end
-- text
eq(text.norm("El HÉROE de las eras: ¡Ñandú!"), "el heroe de las eras nandu", "norm")
eq(text.norm("Assassin's Apprentice"), "assassins apprentice", "apostrophe")
eq(text.cleanTitle("02 - Luna_llena_Jim_Butcher", "Jim Butcher"), "Luna llena", "file name title")
eq(text.cleanTitle("[RVN] Mushoku Tensei - Volumen 16 [SC]"), "Mushoku Tensei - Volumen 16", "brackets")
eq(text.cleanTitle("1984", "George Orwell"), "1984", "a number is a title")
eq(text.cleanTitle("Fahrenheit 451", "Ray Bradbury"), "Fahrenheit 451", "number at the end")
eq(text.firstAuthor("Asimov, Isaac"), "Isaac Asimov", "last, first")
eq(text.firstAuthor("Jeff Grubb\nKate Novak"), "Jeff Grubb", "first of two")
eq(text.originalTitle("<p>Algo</p><p>Título original: Assassin&#39;s Quest</p>"), "Assassin's Quest", "original title")
-- announced books are not missing
local today = "2026-12-27"
eq(text.isOut("2020-11-17", 2020, today), true, "an old book is out")
eq(text.isOut("2031-12-01", 2031, today), false, "announced for another year")
eq(text.isOut("2026-12-28", 2026, today), false, "later this year")
eq(text.isOut("2026-12-27", 2026, today), true, "out today")
eq(text.isOut(nil, 2027, today), false, "only the year, to come")
eq(text.isOut(nil, 2026, today), true, "only the year, this one")
eq(text.isOut(nil, nil, today), nil, "no date")
-- match
local function doc(t, a, alt, pop, comp) return { id = t, title = t, author_names = { a }, alternative_titles = alt, users_count = pop, compilation = comp } end
local red = { title = "Amanecer rojo", authors = "Pierce Brown" }
local d, s = Match.pick(red, { doc("Golden Son", "Pierce Brown"), doc("Red Rising", "Pierce Brown", { "Amanecer Rojo", "Red Rising 1" }, 10) })
eq(d.title, "Red Rising", "translated title"); eq(s >= Match.SURE, true, "translated title is sure")
d, s = Match.pick({ title = "Nemesis", authors = "Isaac Asimov" }, { doc("Nemesis", "James Swallow", nil, 9) })
eq(s < Match.SURE, true, "same title, other author")
local mt = { title = "Mushoku Tensei 14", original = "Mushoku Tensei: Jobless Reincarnation 14", authors = "Rifujin na Magonote" }
d, s = Match.pick(mt, { doc("Mushoku Tensei: Jobless Reincarnation (Light Novel), Vol. 4", "Rifujin na Magonote", nil, 99), doc("Mushoku Tensei: Jobless Reincarnation (Light Novel), Vol. 14", "Rifujin na Magonote", nil, 5) })
eq(d.title:match("%d+$"), "14", "the right volume")
d, s = Match.pick({ title = "Dune", authors = "Frank Herbert" }, { doc("Dune: The Graphic Novel, Book 1", "Frank Herbert", { "Dune" }, 900), doc("Dune", "Frank Herbert", nil, 100) })
eq(d.title, "Dune", "not the graphic novel")
d, s = Match.pick({ title = "La huida de la Eisenstein", original = "The Flight of the Eisenstein", authors = "James Swallow" }, { doc("The Flight of the Eisenstein", "James Swallow", nil, 397, true) })
eq(s >= Match.SURE, true, "exact title marked as a compilation")
d, s = Match.pick({ title = "Las Dos Torres", original = "The Two Towers", authors = "J. R. R. Tolkien" }, { doc("The Fellowship of the Ring", "J.R.R. Tolkien", { "Las Dos Torres" }, 12000), doc("The Two Towers", "J.R.R. Tolkien", { "Las dos torres" }, 9000) })
eq(d.title, "The Two Towers", "a wrong alternative title of a popular book")
d, s = Match.pick({ title = "Dark Imperium", original = "Dark Imperium", authors = "Guy Haley" }, { doc("Plague War", "Guy Haley", { "Dark Imperium: Plague War" }, 100) })
eq(s < Match.SURE, true, "a series name is not a title")
d, s = Match.pick({ title = "Mushoku Tensei: Redundancy 01", original = "Mushoku Tensei: Jobless Reincarnation", authors = "Rifujin na Magonote" }, { doc("Mushoku Tensei: Jobless Reincarnation (Light Novel), Vol. 1", "Rifujin na Magonote", nil, 99) })
eq(s < Match.SURE, true, "a spin-off is not the first volume")
eq(Match.searchText({ title = "El Hobbit", original = "The Hobbit", authors = "J. R. R. Tolkien" }), "The Hobbit J.R.R. Tolkien", "initials together")
d, s = Match.pick({ title = "El Hobbit", original = "The Hobbit", authors = "J. R. R. Tolkien" }, { doc("The Hobbit, or There and Back Again", "J.R.R. Tolkien", nil, 14000), doc("The Art of The Hobbit", "J.R.R. Tolkien", nil, 90) })
eq(d.title:sub(1, 11), "The Hobbit,", "subtitle after a comma"); eq(s >= Match.SURE, true, "and it is sure")
d, s = Match.pick({ title = "Traidor", original = "Betrayer", authors = "Varios autores" }, { doc("Betrayer", "C. J. Cherryh", nil, 400) })
eq(s < Match.SURE, true, "unknown author, common title")
eq(Match.anonymous("Aaron Dembski-Bowden"), false, "Aaron is not AA. VV.")
d, s = Match.pick({ title = "Algo que no existe", authors = "Nadie" }, {}); eq(d, nil, "no results"); eq(s, 0, "no results score")
eq(Match.searchText({ title = "Cuentos de la Herejía", original = "Tales of Heresy", authors = "Varios autores" }), "Tales of Heresy", "no 'various' in the search")
-- groups
local function b(t, se, i, st, a, tags) return { file = t, title = t, series = se, index = i, state = st or "new", authors = a or "", tags = tags, last = 0 } end
local books = { b("Las Dos Torres", "El Señor de los Anillos", 2, "new", "J. R. R. Tolkien"), b("La Comunidad del Anillo", "El Señor de los Anillos", 1, "read", "J. R. R. Tolkien"), b("El Hobbit", nil, nil, "new", "J. R. R. Tolkien"),
    b("Hijo dorado", "Red Rising", 2, "new", "Pierce Brown"), b("Guerra mundial Z", nil, nil, "new", "Max Brooks") }
local g = Groups.build(books, true)
eq(#g.universes, 1, "one universe"); eq(g.universes[1].name, "Tierra Media", "Tolkien"); eq(#g.universes[1].books, 3, "the Hobbit belongs to the universe")
eq(#g.by_series["El Señor de los Anillos"].books, 2, "but not to the series"); eq(g.by_series["El Señor de los Anillos"].books[1].index, 1, "reading order")
eq(#g.loose, 1, "loose books"); eq(Groups.nextIn(g.by_series["El Señor de los Anillos"]).title, "Las Dos Torres", "what comes next")
local fr = {}
for i, t in ipairs({ "Moonshaes", "Moonshaes", "Moonshaes", "Avatar", "Avatar", "Avatar", "Fantasía" }) do fr[i] = b("r" .. i, "Reinos Olvidados", i, "new", "", "Fantasía, " .. t) end
Groups.markSubgroups(fr); g = Groups.build(fr, true)
eq(#g.universes[1].groups, 3, "tags name the trilogies"); eq(g.universes[1].groups[1].name, "Moonshaes", "in order")
for i = 1, 2 do fr[i].hc_series = "The Moonshae Trilogy" end
g = Groups.build(fr, true); eq(#g.universes[1].groups, 3, "Hardcover's name does not split a trilogy the file already names")
print(string.format("tests: %d, failures: %d", n, bad)); os.exit(bad == 0 and 0 or 1)
