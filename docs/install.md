---
description: Install Picassio on a Mac with Homebrew, as a download or from source, and open it for the first time.
---

# Install

Picassio needs macOS 15 or later. It's built for both Apple silicon and Intel Macs, but has only been tested on Apple silicon so far.

=== ":lucide-package: Homebrew"

    ```bash
    brew install --cask jayprio/picassio/picassio
    ```

    Use the full name, as above. It tells [Homebrew](https://brew.sh) which tap to add and that you trust this app.

=== ":lucide-download: Download"

    1. Download the zip from the [latest release](https://github.com/JayPrIO/picassio-app/releases/latest).
    2. Unzip it and move Picassio to **Applications**.

    The [Releases page](https://github.com/JayPrIO/picassio-app/releases) has every version, including test versions marked *Pre-release*.

=== ":lucide-hammer: From source"

    You need Apple's Command Line Tools (`xcode-select --install`) or Xcode.

    ```bash
    git clone https://github.com/JayPrIO/picassio-app.git
    cd picassio-app
    scripts/install.sh
    ```

    This builds the app and copies it to `/Applications`. To install somewhere else, name the folder: `scripts/install.sh ~/Applications`.

    macOS doesn't block an app you built yourself, so you can skip the next step.

## Open it the first time

Picassio isn't notarized by Apple, so macOS blocks it once:

1. Open Picassio. macOS says it can't check the app. Click **Done**.
2. Open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway** next to Picassio.
3. Confirm with your password or Touch ID.

!!! tip "No Open Anyway button?"

    It stays there for about an hour after you try to open the app. Open Picassio again to bring it back. macOS may also ask again after an update.

## Let it see your folders

The first time you open a photo from Desktop, Documents or Downloads, macOS asks whether Picassio may read that folder. Without it, Picassio can show only the photo you opened. macOS may ask again after an update.

## Make it your default viewer

1. Select a photo in Finder and press ++cmd+i++.
2. Choose Picassio under **Open with**.
3. Click **Change All**.

Repeat for each file type you use.

## Update or remove

=== "Update"

    ```bash
    brew upgrade --cask picassio
    ```

=== "Remove"

    ```bash
    brew uninstall --zap --cask picassio
    ```

    `--zap` also removes Picassio's settings. Your photos are never touched.

If you downloaded the app yourself, replace it with the new version or move it to the Trash.

## Try a test version

See what's coming before it's released, and [tell us](https://github.com/JayPrIO/picassio-app/issues/new/choose) if something breaks.

=== ":lucide-flask-conical: Beta"

    The next version, almost finished.

    ```bash
    brew install --cask jayprio/picassio/picassio@beta
    ```

=== ":lucide-bird: Canary"

    Every change as soon as it's built, so things can break. Work on copies of your photos.

    ```bash
    brew install --cask jayprio/picassio/picassio@canary
    ```

You can have one version of Picassio at a time, and all of them share your settings. To switch, remove the one you have first:

```bash
brew uninstall --cask picassio
```

Use `picassio@beta` or `picassio@canary` in that command, and in the ones for updating, if that's what you have.

Test versions move on to the release once it's out. While there's no newer test version, you get the current release.

Without Homebrew, download a version marked *Pre-release* from the [Releases page](https://github.com/JayPrIO/picassio-app/releases).
