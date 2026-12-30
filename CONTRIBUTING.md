# Contributing

Thanks for helping! Bug reports, ideas, documentation and code are all welcome.

## Report a problem or suggest a feature

[Open an issue](https://github.com/JayPrIO/picassio-app/issues/new/choose) and pick a form. Security problems go through [SECURITY.md](SECURITY.md) instead.

Issues are public, and photos often contain the place where they were taken. Remove the location before you attach one.

## Send a change

For anything bigger than a small fix, open an issue first so we can agree on it before you spend time on it.

1. Fork the repository and make a branch from `master`.
2. Make your change. The [development guide](https://picassio.apps.jaypr.io/develop/) explains how the code is laid out.
3. Add a test for it, and run them all:

    ```bash
    scripts/test.sh
    ```

    Nothing appears on screen. You need Apple's Command Line Tools (`xcode-select --install`) or Xcode.
4. Open a pull request against `master`.

GitHub then tests and builds your change, and scans it for security problems. If it's your first pull request here, a maintainer has to start those checks.

## Keep in mind

- Picassio uses only what comes with macOS, so please don't add packages.
- Nothing may write to a photo until the user saves.
- Leave the `VERSION` file alone. Maintainers raise it when they release.
- If your change affects how the app works, update the pages in `docs` too.
- Give your pull request a title that users understand, because it goes in the changelog.

Your contribution is released under the [MIT License](LICENSE).
