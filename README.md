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

You need [KOReader](https://github.com/koreader/koreader) already installed, and a free [Hardcover](https://hardcover.app) account if you want suggestions, your lists and progress sync. Without an account, your library and progress still work.

1. Download **`tapadura.koplugin.zip`** from the [latest release](https://github.com/sandyeveliz/tapadura.koplugin/releases/latest) and unzip it. You get a folder called `tapadura.koplugin`.
2. Connect your e-reader to the computer and copy that whole folder into KOReader's `plugins` folder:

   | Device | Folder |
   |---|---|
   | Kindle | `koreader/plugins/` |
   | Kobo | `.adds/koreader/plugins/` (hidden folder) |
   | PocketBook | `applications/koreader/plugins/` |
   | Android | `koreader/plugins/` |

   It should end up as `koreader/plugins/tapadura.koplugin/main.lua`.
3. Add your Hardcover key, as explained below.
4. Eject the device and restart KOReader. Tapadura opens by itself.
5. In Discover, tap **Link my library**. It takes about two seconds a book, and you can keep reading meanwhile.

### Your Hardcover key

Each person uses their own key. Get yours at [hardcover.app/account/api](https://hardcover.app/account/api). It needs to read the catalog and your library, and to write to your library. Do not use one with the `all` permission: that one can delete your account.

Then choose one way:

- **From the computer (easier, nothing to type on the device).** Inside `tapadura.koplugin`, rename `tapadura_config.example.lua` to `tapadura_config.lua`, open it with any text editor and put the key between the quotes:

  ```lua
  return {
      token = "your key here",
  }
  ```

  On Windows, turn on *View → File name extensions* first, so the file does not end up as `.lua.txt`.
- **On the device.** Open **Discover → Connect my account** and type or paste the key.

If you do both, the one typed on the device is used.

The key is stored as plain text on your device and is only sent to Hardcover. Never share `tapadura_config.lua` or `koreader/settings/tapadura.lua`. If it ever leaks, delete it on that same Hardcover page and create another.

### Update

Copy the new `tapadura.koplugin` folder over the old one and accept replacing files. Do not delete the old folder first if your key is in `tapadura_config.lua`. Your links, favorites and goals are kept elsewhere.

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

[Apache 2.0](LICENSE). Copyright 2026 Sandy Veliz · [sandyveliz.vercel.app](https://sandyveliz.vercel.app)
