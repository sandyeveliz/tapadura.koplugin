# Tapadura

**English** · [Español](README.es.md)

A home screen, library and reading tracker for [KOReader](https://github.com/koreader/koreader), backed by [Hardcover](https://hardcover.app). It runs inside KOReader, so it is not tied to one brand of e-reader. Not an official Hardcover or KOReader plugin.

- **Home:** keep reading, what you also started, and your "Want to read" list.
- **Favorites:** any book you mark, whether you have the file or not.
- **Library:** by universe, series, standalone or everything, as covers or as a list.
- **Discover:** books similar to what you read, and what is missing from your series.
- **Progress:** pages and time per week, month and year, with goals.
- **Reading look:** the same font, size, line spacing and margins in every book.

The interface is in English and Spanish. It follows KOReader's language, or you can choose one in *Tools → Tapadura → Language*.

> Early version. Used daily on a Kindle Paperwhite 5 with KOReader v2026.07.1, and tried on desktop KOReader at four screen sizes. Reports from other devices are very welcome.

## Install

1. Download this repository (**Code → Download ZIP**) and unzip it.
2. Rename the folder to exactly `tapadura.koplugin` and copy it to `koreader/plugins/`.
3. Restart KOReader.
4. In Discover, tap **Connect my account** and paste your key from `hardcover.app/account/api`. You can also copy `tapadura_config.example.lua` to `tapadura_config.lua` and put it there.
5. Tap **Link my library**. It takes about two seconds a book.

The key needs to read the catalog and your library, and to write to your library. Do not use one with the `all` permission: that one can delete your account. The key is stored as plain text on your device, so never share `tapadura_config.lua` or `koreader/settings/tapadura.lua`.

Keep CoverBrowser on (it comes with KOReader): covers and titles come from it.

## Getting around

- Tap a book to open it. Press and hold for its actions.
- To go home from a book: KOReader's menu → **☰** → **Back to home**, or the file cabinet icon.
- From the file browser, the house icon brings you back.

## Offline

Library, favorites, progress and reading never use the network. Hardcover data is shown as it was last saved, and is requested in a separate process that does not hold up the screen. Tapadura never turns Wi-Fi on by itself.

Your progress is noted when you close or finish a book and when the device sleeps. Without a connection it waits in `settings/tapadura_queue.lua` and is sent later.

If Tapadura ever fails to open, the next time it stays closed and leaves you in the file browser. You can also turn it off in *Tools → Tapadura → Open Tapadura at startup*.

## Contributing

[Issues](https://github.com/sandyeveliz/tapadura.koplugin/issues) are open to everyone: bugs, ideas and device reports. Code changes come as pull requests from a fork; only the maintainer pushes to `main`. **Remove your Hardcover key from any log or file you attach.**

| File | What it does |
|---|---|
| `main.lua` | startup, safe mode, noting what was read |
| `tapadura/home.lua` | every screen |
| `tapadura/kit.lua`, `covers.lua` | visual pieces and covers |
| `tapadura/library.lua`, `groups.lua`, `universes.lua` | local library, series and universes |
| `tapadura/look.lua` | the shared reading look |
| `tapadura/hc.lua`, `data.lua`, `match.lua`, `sync.lua` | Hardcover: requests, saved data, matching, sending |
| `tapadura/i18n.lua` | Spanish texts (English lives in the code) |

Before opening a pull request, on Linux, macOS or WSL with `luajit` and `python3`:

```bash
bash dev/check.sh
```

## License

[Apache 2.0](LICENSE). Copyright 2026 Sandy Veliz · [sandyveliz.com](https://www.sandyveliz.com)
