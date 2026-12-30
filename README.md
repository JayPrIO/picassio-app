<div align="center">

<img src="docs/images/icon.png" width="128" alt="Picassio app icon">

# Picassio

**Open one photo. Browse the whole folder.**

A free, open-source photo viewer for Mac, inspired by Google's Picasa Photo Viewer.

[![Latest release](https://img.shields.io/github/v/release/JayPrIO/picassio-app?label=release&color=2f6fdb)](https://github.com/JayPrIO/picassio-app/releases/latest)
[![Build](https://github.com/JayPrIO/picassio-app/actions/workflows/pipeline.yml/badge.svg?branch=master)](https://github.com/JayPrIO/picassio-app/actions/workflows/pipeline.yml)
![macOS 15 or later](https://img.shields.io/badge/macOS-15%2B-555)
[![MIT license](https://img.shields.io/github/license/JayPrIO/picassio-app?color=555)](LICENSE)

[**Install**](#install) · [**Features**](#features) · [**Shortcuts**](#shortcuts) · [**FAQ**](#faq) · [**Documentation**](https://picassio.apps.jaypr.io/)

<img src="docs/images/viewer.png" width="860" alt="Picassio showing a photo in a window, with thumbnails, slideshow and zoom controls below it">

</div>

```bash
brew install --cask jayprio/picassio/picassio
```

## Why Picassio?

Double-click a photo in Preview and you see that one photo. To see the next, you go back to Finder.

Picasa's viewer had a better idea: open any photo, press an arrow key, and keep going. Picassio brings that to the Mac. Open one photo and the rest of its folder is already there, with a slideshow ready to start from where you are.

## Features

| | |
|---|---|
| 🖼️ **The whole folder, from one photo** | Page through with the arrow keys, the on-screen arrows or the thumbnails, in the same order as Finder's name sorting. |
| ▶️ **A slideshow that's always ready** | Press <kbd>Space</kbd> to start from the photo you're on. Choose 1 to 30 seconds per photo. |
| 🎚️ **Quick edits** | Crop, rotate, flip and straighten. Adjust exposure, contrast, shadows, warmth, sharpness and more, or let Auto Fix do it. |
| 🛟 **Nothing saved behind your back** | Your files change only when you save. Undo as much as you like, and Picassio asks before closing with unsaved edits. |
| 📷 **RAW and modern formats** | ARW, CR3, NEF, RAF, DNG, HEIC, AVIF, WebP, JPEG XL, PSD and more. |
| 📤 **Export one photo or all of them** | Convert a whole folder to JPEG, PNG, HEIC, AVIF or TIFF, with a quality setting and maximum size. |
| 🪟 **Window or full screen** | Work in a normal window, or let the photo float over your dimmed desktop. Press <kbd>F</kbd> to switch. |
| 🪶 **Small and private** | A 1.6 MB download with no account, no tracking and no internet connection. Written in Swift using only Apple's frameworks. |

<div align="center">
<br>
<img src="docs/images/editing.png" width="860" alt="The edit panel open beside a photo, with buttons for Auto Fix, crop, rotate and flip, and sliders for light and color">
<br><sub>The edit panel. The orange dot marks a photo with unsaved edits.</sub>
</div>

## Install

**With [Homebrew](https://brew.sh)** (macOS 15 or later):

```bash
brew install --cask jayprio/picassio/picassio
```

**Without Homebrew:** download the zip from the [latest release](https://github.com/JayPrIO/picassio-app/releases/latest), unzip it, and move Picassio to Applications.

> [!IMPORTANT]
> **macOS blocks Picassio the first time you open it**, because the app isn't notarized by Apple. Open it once and click **Done**. Then go to **System Settings > Privacy & Security** and click **Open Anyway**.

**Open your photos with it by default:** select a photo in Finder, press <kbd>⌘</kbd><kbd>I</kbd>, choose Picassio under *Open with*, and click **Change All**. Repeat for each file type.

**Want to try what's next?** Install `jayprio/picassio/picassio@beta` for the almost finished version, or `jayprio/picassio/picassio@canary` for every change as it's built.

[Updating, removing, test versions and building from source →](https://picassio.apps.jaypr.io/install/)

## Shortcuts

| Browse | | Edit | |
|---|---|---|---|
| <kbd>←</kbd> <kbd>→</kbd> | Previous / next photo | <kbd>E</kbd> | Edit panel |
| <kbd>Space</kbd> | Play / pause slideshow | <kbd>C</kbd> | Crop |
| <kbd>+</kbd> <kbd>−</kbd> | Zoom in / out | <kbd>⌘</kbd><kbd>R</kbd> / <kbd>⌘</kbd><kbd>L</kbd> | Rotate right / left |
| <kbd>0</kbd> / <kbd>1</kbd> | Fit to screen / 100% | <kbd>⌘</kbd><kbd>Z</kbd> | Undo |
| <kbd>F</kbd> | Window / full screen | <kbd>⌘</kbd><kbd>S</kbd> / <kbd>⇧</kbd><kbd>⌘</kbd><kbd>S</kbd> | Save / Save As |
| <kbd>Esc</kbd> | Step back, then close | <kbd>⇧</kbd><kbd>⌘</kbd><kbd>E</kbd> | Export |

You can also pinch or use the mouse wheel to zoom, and drag to move around. [All shortcuts →](https://picassio.apps.jaypr.io/shortcuts/)

## Formats

| | |
|---|---|
| **Opens** | JPEG, PNG, HEIC, AVIF, TIFF, WebP, JPEG XL, GIF (first frame), PSD, BMP, and RAW files such as ARW, CR2, CR3, NEF, RAF, ORF, RW2 and DNG |
| **Saves and exports** | JPEG, PNG, HEIC, AVIF, TIFF |

RAW support depends on the cameras macOS knows. For other cameras, Picassio shows the preview stored in the file, if there is one. It hasn't been tested with real camera files yet, so [reports are welcome](https://github.com/JayPrIO/picassio-app/issues/new).

## FAQ

<details>
<summary><b>Will it change my photos?</b></summary>
<br>

Only when you save. **Save replaces the original and keeps no backup**, so use Save As to keep both. RAW, WebP, PSD and GIF files are never replaced: Picassio asks for a new file instead. Camera data, location and color profile are kept. [More about saving →](https://picassio.apps.jaypr.io/editing/)
</details>

<details>
<summary><b>Does it send my photos anywhere?</b></summary>
<br>

No. Picassio has no code that connects to the internet, and you can check that in the [source](Sources).
</details>

<details>
<summary><b>Why does macOS ask for access to my folder?</b></summary>
<br>

To show the other photos in it. macOS protects Desktop, Documents and Downloads, so it asks the first time. If you say no, Picassio shows only the photo you opened.
</details>

<details>
<summary><b>Why isn't it notarized?</b></summary>
<br>

Notarizing needs a paid Apple developer account, which this project doesn't have yet. You can read the code and [build it yourself](https://picassio.apps.jaypr.io/develop/) instead, and macOS won't block a copy you built.
</details>

<details>
<summary><b>Does it work on Intel Macs?</b></summary>
<br>

It's built for both Apple silicon and Intel, but has only been tested on Apple silicon. If you try it on an Intel Mac, [tell us how it went](https://github.com/JayPrIO/picassio-app/issues/new/choose).
</details>

<details>
<summary><b>Is this Google's Picasa?</b></summary>
<br>

No. Picassio is a new app inspired by Picasa's viewer. It isn't connected to or endorsed by Google, and it doesn't include Picasa's albums, face tags or syncing.
</details>

## Help make it better

- ⭐ **Star the repo** if you like it, so more people can find it.
- 🐞 **[Report a problem or suggest a feature](https://github.com/JayPrIO/picassio-app/issues/new/choose).** For a photo that won't open, include its format and camera model. Found a security problem? [Report it privately](SECURITY.md).
- 🛠️ **Send a pull request.** You only need Apple's Command Line Tools:

```bash
git clone https://github.com/JayPrIO/picassio-app.git
cd picassio-app
scripts/test.sh    # runs the tests, with nothing on screen
scripts/build.sh   # builds build/Picassio.app
```

[CONTRIBUTING.md](CONTRIBUTING.md) has the steps, and the [development guide](https://picassio.apps.jaypr.io/develop/) explains how the code is laid out.

## License

[MIT](LICENSE) © 2026 Jay Prajapati
