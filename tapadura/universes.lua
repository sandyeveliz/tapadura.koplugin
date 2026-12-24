--[[ Universes: a level above series. Hardcover has no such field, so the well-known ones are
    listed here, and the rest is deduced from Hardcover (see groups.lua).
    Each entry: name, and patterns looked for in the normalised series name ("series"), in the
    author ("author", all books of that author's listed titles) or in the keywords ("tags").
    "suggest": Hardcover ids of series worth showing when the reader has none of them. ]]
return {
    { name = "Cosmere", series = { "mistborn", "nacidos de la bruma", "stormlight", "archivo de las tormentas", "cosmere", "elantris", "warbreaker", "white sand", "arena blanca" }, titles = { "elantris", "warbreaker", "el aliento de los dioses", "tress of the emerald sea", "trenza del mar esmeralda", "arcanum" }, author = "sanderson" },
    { name = "Tierra Media", en = "Middle-earth", series = { "lord of the rings", "senor de los anillos", "middle earth", "tierra media" }, titles = { "hobbit", "silmaril", "hurin", "gondolin", "beren", "unfinished tales", "cuentos inconclusos" }, author = "tolkien", suggest = { 127396 } },
    { name = "Reinos Olvidados", en = "Forgotten Realms", series = { "forgotten realms", "reinos olvidados", "drizzt", "dark elf", "elfo oscuro", "icewind dale", "moonshae" }, tags = { "forgotten realms", "reinos olvidados" }, suggest = { 5806 } },
    { name = "Dragonlance", series = { "dragonlance" }, tags = { "dragonlance" } },
    { name = "Warhammer 40.000", en = "Warhammer 40,000", series = { "warhammer", "horus heresy", "herejia de horus", "eisenhorn", "ravenor", "dark imperium", "dawn of fire", "amanecer de fuego", "blood angels", "ultramarines", "gaunts ghosts", "space marine", "siege of terra" }, tags = { "warhammer 40" } },
    { name = "Fundación", en = "Foundation universe", series = { "foundation", "fundacion", "robot", "galactic empire" }, author = "asimov" },
    { name = "Malaz", en = "Malazan", series = { "malaz" } },
    { name = "Discworld", series = { "discworld", "mundodisco" } },
    { name = "Star Wars", series = { "star wars" }, tags = { "star wars" } },
    { name = "Grishaverse", series = { "grisha", "shadow and bone", "six of crows", "seis de cuervos", "king of scars" } },
    { name = "Reino de los Vetulus", en = "Realm of the Elderlings", series = { "farseer", "vatidico", "liveship", "leyes del mar", "tawny man", "profeta blanco", "rain wild", "fitz and the fool", "elderlings" }, author = "hobb" },
    { name = "El Círculo del Mundo", en = "First Law World", series = { "first law", "primera ley", "age of madness", "era de la locura" }, author = "abercrombie" },
    { name = "Mundo de Hielo y Fuego", en = "World of Ice and Fire", series = { "ice and fire", "hielo y fuego", "dunk and egg" } },
    { name = "The Witcher", series = { "witcher", "geralt" } },
}
