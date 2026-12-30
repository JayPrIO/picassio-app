#!/usr/bin/env python3
"""Writes docs/changelog.md from the releases on GitHub. scripts/docs.sh runs this.

Only full releases are listed, such as 1.2.0. GH_TOKEN is optional, but without it
GitHub only answers a few requests an hour.
"""
import datetime
import json
import os
import pathlib
import re
import sys
import urllib.request

REPO = "JayPrIO/picassio-app"
PAGE = pathlib.Path(__file__).resolve().parent.parent / "docs" / "changelog.md"

HEADER = f"""---
description: What's new in each release of Picassio.
---

# Changelog

What's new in each release. [Test versions](install.md#try-a-test-version) are on the [Releases page](https://github.com/{REPO}/releases).
"""


def fetch():
    """Every release, newest first, with its notes as HTML."""
    releases = []
    while len(releases) % 100 == 0:
        request = urllib.request.Request(
            f"https://api.github.com/repos/{REPO}/releases?per_page=100&page={len(releases) // 100 + 1}",
            # GitHub removes scripts and other unsafe HTML from these notes. That matters
            # because they contain the titles of pull requests, which anyone can write.
            headers={"Accept": "application/vnd.github.html+json"},
        )
        if token := os.environ.get("GH_TOKEN"):
            request.add_unredirected_header("Authorization", f"Bearer {token}")
        with urllib.request.urlopen(request, timeout=20) as response:
            page = json.load(response)
        if not page:
            break
        releases += page
    return releases


def page(releases):
    entries = []
    for release in releases:
        version = release["tag_name"]
        if release["draft"] or release["prerelease"] or not re.fullmatch(r"\d+\.\d+\.\d+", version):
            continue
        # The version is a heading of this page, so the headings in its notes go below it.
        notes = re.sub(r"<(/?)h([1-5])(?=[ >])", lambda tag: f"<{tag[1]}h{int(tag[2]) + 1}", release["body_html"] or "")
        # A blank line would end the HTML, and the rest would be read as Markdown.
        notes = re.sub(r"\n\s*\n", "\n", notes).strip()
        day = datetime.date.fromisoformat(release["published_at"][:10])
        entries.append((tuple(map(int, version.split("."))), f"""
## {version} {{ #v{version.replace(".", "-")} }}

{day:%B} {day.day}, {day.year} · [Download](https://github.com/{REPO}/releases/tag/{version})

<div class="release-notes">
{notes}
</div>
"""))
    entries.sort(reverse=True)
    return HEADER + ("".join(entry for _, entry in entries) or "\nNothing has been released yet.\n")


try:
    PAGE.write_text(page(fetch()), encoding="utf-8")
except OSError as error:
    # On GitHub, stop: the website keeps its current changelog instead of losing it.
    if os.environ.get("CI"):
        sys.exit(f"error: couldn't get the releases from GitHub: {error}")
    print(f"warning: the changelog is empty, because GitHub didn't answer: {error}", file=sys.stderr)
    PAGE.write_text(HEADER, encoding="utf-8")
