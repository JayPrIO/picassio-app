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
| `master*` | Stable pre-release, and the docs website if the branch is `master` | `1.2.0-stable.1` |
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

3. On `develop`, raise the number in `VERSION`. Until you do, the pipeline refuses to publish more builds of a version that is already out.

The pipeline also refuses a tag that doesn't match `VERSION` or isn't on a `master*` branch.

## Homebrew

[homebrew-picassio](https://github.com/JayPrIO/homebrew-picassio) checks for a new release every hour and updates itself. It only picks up plain versions such as `1.2.0`. To update it right away, open its **Actions** tab, choose **Update cask**, and click **Run workflow**.

## Set up GitHub once

1. Create two public repositories, `picassio-app` and `homebrew-picassio`, and push the matching folder to each.
2. In `picassio-app`, make `master` the default branch.
3. In `picassio-app`, open **Settings > Pages** and set **Source** to **GitHub Actions**. Do this before the first push to `master`, or rerun the *Publish docs* job afterwards.
4. To use a custom domain, add a `CNAME` record for it that points to `jayprio.github.io`. Enter the domain under **Settings > Pages > Custom domain**, turn on **Enforce HTTPS**, and set `site_url` in `zensical.toml` to match. GitHub then redirects the old address.
5. In `picassio-app`, open **Settings > Advanced Security** and turn on **Private vulnerability reporting**. `SECURITY.md` sends people there.
