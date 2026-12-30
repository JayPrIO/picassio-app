---
description: Build and test Picassio from source, and find your way around the code.
---

# Build it yourself

You need Apple's Command Line Tools (`xcode-select --install`) or Xcode. There are no other dependencies.

```bash
git clone https://github.com/JayPrIO/picassio-app.git
cd picassio-app
scripts/test.sh
scripts/build.sh
```

| Command | What it does |
|---|---|
| `scripts/build.sh` | Builds `build/Picassio.app`. `CONFIG=debug` builds faster. |
| `scripts/install.sh` | Builds it and copies it to `/Applications` |
| `scripts/test.sh` | Runs the automated tests. Nothing appears on screen. |
| `scripts/docs.sh serve` | Shows this website at `http://127.0.0.1:8000` as you edit. Needs Python 3.11 or newer (`brew install python`). |
| `scripts/docs.sh website` | Builds everything GitHub publishes, with a preview of each branch |

To send your change, see [CONTRIBUTING.md](https://github.com/JayPrIO/picassio-app/blob/master/CONTRIBUTING.md).

## Where things are

| Folder | What's in it |
|---|---|
| `Sources/PicassioKit` | Folders, decoding, edits, saving and slideshow timing. No interface code. |
| `Sources/Picassio` | The window, canvas, controls and menus |
| `Tests` | Tests for both. They create their own photos. |
| `docs` | This website. Add new pages to `nav` in `zensical.toml`. The changelog is written from the releases on GitHub. |
| `scripts` | Everything the pipeline runs, so you can run it too |

## Change the icon

```bash
swift scripts/make-icon.swift build/AppIcon.iconset
iconutil -c icns -o Resources/AppIcon.icns build/AppIcon.iconset
```

The first command draws the icon in every size, and the second packs them into one file.
