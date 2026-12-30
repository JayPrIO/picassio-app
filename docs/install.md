# Install

Picassio needs macOS 15 or later. It is built for both Apple silicon and Intel Macs, but has only been tested on Apple silicon so far.

## With Homebrew

```bash
brew install --cask jayprio/picassio/picassio
```

Use the full name, as above: it tells [Homebrew](https://brew.sh) which tap to add and that you trust this app.

### The first time you open it

Picassio isn't notarized by Apple, so macOS blocks it once:

1. Open Picassio. macOS says it can't check the app. Click **Done**.
2. Open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway** next to Picassio.
3. Confirm with your password or Touch ID.

The button stays there for about an hour after you try to open the app. macOS may ask again after an update.

### Update or remove

```bash
brew upgrade --cask picassio
```

```bash
brew uninstall --zap --cask picassio
```

`--zap` also removes Picassio's settings. Your photos are never touched.

## From the Releases page

Every version is on the [Releases page](https://github.com/JayPrIO/picassio-app/releases), including test versions marked *Pre-release*. Download the zip, unzip it, and move Picassio to Applications. The first-time steps above apply here too.

## From source

You need Apple's Command Line Tools (`xcode-select --install`) or Xcode. In a copy of [the repository](https://github.com/JayPrIO/picassio-app):

```bash
scripts/install.sh
```

This builds the app and copies it to `/Applications`. To install somewhere else, name the folder: `scripts/install.sh ~/Applications`. macOS doesn't block an app you built yourself.

## Make it your default viewer

Select a photo in Finder, press ⌘I, choose Picassio under *Open with*, then click *Change All*. Repeat for each file type you use.

## Folder access

The first time you open a photo from Desktop, Documents or Downloads, macOS asks whether Picassio may read that folder. Without it, Picassio can show only the photo you opened. macOS may ask again after an update.
