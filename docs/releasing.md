---
description: How Picassio's versions, release pipeline and Homebrew cask work.
---

# Publish a release

GitHub Actions tests and builds every push and pull request. Where you push decides what gets published:

| Push to | Publishes | Example |
|---|---|---|
| `feature*`, or a pull request | Nothing | |
| `develop*` | Canary pre-release | `1.2.0-canary.4` |
| `release*` | Beta pre-release | `1.2.0-beta.2` |
| `master*` | Stable pre-release | `1.2.0-stable.1` |
| Tag `1.2.0` on a `master*` commit | Release | `1.2.0` |

The first three numbers come from the `VERSION` file. The last one counts up by itself.

GitHub ties every release to a tag, so the pipeline also creates tags such as `1.2.0-canary.4`. Only create the plain `1.2.0` tags yourself.

!!! tip "Naming branches"

    Name extra branches like `develop-photos`, not `develop/photos`. Git can't hold `develop` and `develop/photos` at the same time.

## Release a version

1. Check that `VERSION` holds the number you want, and merge to `master`.
2. Wait for the pipeline to pass, then tag that commit:

    ```bash
    git tag 1.2.0 && git push origin 1.2.0
    ```

3. Read the notes on the new release. If you change them, [update the changelog](#changelog) too.
4. On `develop`, raise the number in `VERSION`. Until you do, the pipeline refuses to publish more builds of a version that is already out.

The pipeline also refuses a tag that doesn't match `VERSION` or isn't on a `master*` branch.

## Changelog

The [changelog](changelog.md) shows the notes of every full release. It updates by itself a few minutes after the release is published.

GitHub writes the notes from the titles of the pull requests merged since the last full release, so give pull requests titles that users understand. These labels sort them:

| Label | Listed under |
|---|---|
| `enhancement` | New |
| `bug` | Fixed |
| None of these | Also changed |
| `documentation` or `dependencies` | Left out |

To change an entry, edit the notes on the [Releases page](https://github.com/JayPrIO/picassio-app/releases). Then open **Actions > Docs** and click **Run workflow**.

## Homebrew

[homebrew-picassio](https://github.com/JayPrIO/homebrew-picassio) checks for new versions every hour and updates itself. To update it right away, open its **Actions** tab, choose **Update casks**, and click **Run workflow**.

| People install | They get the newest of |
|---|---|
| `picassio` | Releases |
| `picassio@beta` | Releases, stable and beta pre-releases |
| `picassio@canary` | Every version |

For the same number, canary comes before beta, then stable, then the release. So `1.2.0-beta.1` replaces `1.2.0-canary.9`, and `1.2.0` replaces both.

## Docs

The docs are published on every push, each branch at its own address:

| Push to | Address |
|---|---|
| `master` | `picassio.apps.jaypr.io` |
| `feature*`, `develop*`, `release*` | `picassio.apps.jaypr.io/preview/<branch>/` |

So `feature/new-crop` is at `picassio.apps.jaypr.io/preview/feature/new-crop/`. Its pull request links there with **View deployment**. Previews carry a notice, stay out of search engines, and go away when the branch is deleted.

Pull requests from forks and from Dependabot are checked but not published.

## Set up GitHub once

1. Create two public repositories, `picassio-app` and `homebrew-picassio`, and push the matching folder to each.
2. In `picassio-app`, make `master` the default branch.
3. In `picassio-app`, open **Settings > Pages** and set **Source** to **GitHub Actions**. Do this before the first push to `master`, or rerun the *Docs* workflow afterwards. Under **Settings > Environments > github-pages**, allow `feature*`, `develop*` and `release*` branches too, or they get no preview.
4. To use a custom domain, add a `CNAME` record for it that points to `jayprio.github.io`. Enter the domain under **Settings > Pages > Custom domain**, turn on **Enforce HTTPS**, and set `site_url` in `zensical.toml` to match. GitHub then redirects the old address.
5. In `picassio-app`, open **Settings > Advanced Security** and turn on **Private vulnerability reporting**. `SECURITY.md` sends people there.
