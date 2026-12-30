# Security

## Report a problem

Please don't open a public issue for a security problem. Use **[Report a vulnerability](https://github.com/JayPrIO/picassio-app/security/advisories/new)** on the Security tab instead, which only the maintainers can read.

If that page isn't available, open an issue that only asks for a private way to reach us, with no details.

It helps to include:

- your Picassio and macOS versions
- what happens, and the steps to make it happen
- the photo that causes it, if there is one

This is a small project, so there is no bounty and no guaranteed response time.

## Supported versions

Only the [latest release](https://github.com/JayPrIO/picassio-app/releases/latest) gets fixes.

## What counts

- A photo or folder that makes Picassio crash, run code or use up all memory
- Picassio changing or deleting a file you didn't ask it to
- A saved or exported photo that still contains something you removed, such as the part outside a crop
- A way to change what the release pipeline or the Homebrew cask delivers

macOS itself decodes the photos. If the same photo also breaks Preview, [report it to Apple](https://security.apple.com) too.

## Good to know

- Picassio has no code that connects to the internet.
- It isn't sandboxed, because the sandbox would block the other photos in the folder. It can read and write whatever your account can.
- It isn't notarized by Apple. Releases are built from this repository by GitHub Actions, and Homebrew checks each download against a recorded checksum.
- Saved and exported photos keep the location stored in the original.
