# Build it yourself

You need Apple's Command Line Tools (`xcode-select --install`) or Xcode. There are no other dependencies. To send your change, see [CONTRIBUTING.md](https://github.com/JayPrIO/picassio-app/blob/master/CONTRIBUTING.md).

| Command | What it does |
|---|---|
| `scripts/build.sh` | Builds `build/Picassio.app`. `CONFIG=debug` builds faster. |
| `scripts/install.sh` | Builds it and copies it to `/Applications` |
| `scripts/test.sh` | Runs the automated tests. Nothing appears on screen. |
| `scripts/docs.sh serve` | Shows this website at `http://127.0.0.1:8000` as you edit |

## Where things are

- `Sources/PicassioKit`: folders, decoding, edits, saving, slideshow timing. No interface code.
- `Sources/Picassio`: the window, canvas, controls and menus.
- `docs`: this website. Add new pages to `nav` in `mkdocs.yml`.
- `swift scripts/make-icon.swift build/AppIcon.iconset` redraws the icon; `iconutil -c icns` packs it into `Resources/AppIcon.icns`.
