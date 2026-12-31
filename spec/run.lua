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
-- alphabetical lists
eq(text.sortKey(text.norm("The Expanse")), "expanse", "articles do not count"); eq(text.sortKey(text.norm("El Hobbit")), "hobbit", "in Spanish too"); eq(text.sortKey("it"), "it", "one word")
eq(text.initial("1984"), "#", "numbers together"); eq(text.initial(""), "#", "nothing to sort by"); eq(text.initial("nandu"), "N", "a letter")
local ls = text.letters({ "1984", "ana", "asi", "casa", "dado" }, 10)
eq(#ls, 4, "only the letters there are"); eq(ls[2].label, "A", "in order"); eq(ls[2].first, 2, "where it starts"); eq(ls[2].last, 3, "and ends")
ls = text.letters({ "1984", "ana", "asi", "casa", "dado" }, 2)
eq(#ls, 2, "no more than fit"); eq(ls[1].label .. " " .. ls[2].label, "#-A C-D", "the ones with fewer books share"); eq(ls[2].first, 4, "from the first of them"); eq(#text.letters({}, 5), 0, "an empty list")
g = Groups.build(books, true)
eq(g.az.title[1].title, "La Comunidad del Anillo", "titles from A to Z"); eq(g.az.author[1].name, "Max Brooks", "authors by surname"); eq(#g.az.author, 3, "each author once")
eq(#g.by_author["J. R. R. Tolkien"].groups, 2, "an author's series, and the rest"); eq(g.by_author["J. R. R. Tolkien"].groups[2].name, "", "the rest at the end")
local two = Groups.build({ b("x", nil, nil, "new", "J.R.R. Tolkien"), b("y", nil, nil, "new", "J. R. R. Tolkien"), b("z"), b("w", nil, nil, "new", "Varios autores") }, true)
eq(#two.az.author, 3, "one author written in two ways"); eq(two.az.author[3].name, "Varios autores", "not a surname"); eq(#two.by_author[""].books, 1, "a book without author")
eq(text.writer({ { role = "Illustrator", name = "Erik Wilson" }, { role = "Author", name = "Matt Dinniman" } }), "Matt Dinniman", "the author, not the illustrator")
eq(text.writer({ { name = "A" }, { role = "Author", name = "B" } }), "A", "no role is an author"); eq(text.writer({ { role = "Editor", name = "E" } }), "E", "better than nobody"); eq(text.writer({}), nil, "nobody")
-- plan: pages a day
local Plan = require("tapadura/plan")
eq(Plan.day("2026-12-28") + 4, Plan.day("2027-01-01"), "across a year"); eq(Plan.day("2028-03-01") - Plan.day("2028-02-28"), 2, "a leap year")
for _, s in ipairs({ "2026-01-01", "2026-12-31", "2028-02-29", "2100-03-01" }) do eq(Plan.date(Plan.day(s)), s, "there and back " .. s) end
local t0 = Plan.day("2026-12-28")
local carl, kings = { left = 306, by = Plan.day("2027-01-08") }, { left = 776, by = Plan.day("2027-03-15") }
eq(Plan.need({ kings, carl }, t0), 26, "the first to end sets the pace"); eq(carl.rate, 26, "its own pace"); eq(kings.rate, 12, "the next one starts after it")
eq(Plan.need({ { left = 10, by = t0 + 9 }, { left = 990, by = t0 + 19 } }, t0), 50, "a long one later weighs more")
eq(Plan.need({ { left = 100, by = t0 - 1 } }, t0), 0, "a late one does not count"); eq(Plan.need({}, t0), 0, "without goals")
local same = { { left = 50, by = t0 + 4 }, { left = 50, by = t0 + 4 } }
eq(Plan.need(same, t0), 20, "two for the same day"); eq(same[2].rate, 10, "each its part")
eq(Plan.need({ { left = 30, by = t0 } }, t0), 30, "for today")
eq(Plan.behind(306, 306, t0, t0 + 11, t0), 0, "the first day is on time"); eq(Plan.behind(306, 228, t0, t0 + 11, t0 + 6), 3, "stopped for days"); eq(Plan.behind(300, 100, t0, t0 + 9, t0 + 3), -3, "ahead")
eq(Plan.ends(228, 25.5, t0 + 6), t0 + 14, "the same pace, a later day"); eq(Plan.ends(0, 10, t0), t0, "nothing left")
print(string.format("tests: %d, failures: %d", n, bad)); os.exit(bad == 0 and 0 or 1)
