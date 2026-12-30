#!/bin/bash
# Builds the website from docs/ into build/site. `scripts/docs.sh serve` shows
# it at http://127.0.0.1:8000 and updates as you edit.
set -euo pipefail
cd "$(dirname "$0")/.."
tools=build/docs-tools
export NO_MKDOCS_2_WARNING=1 # the version is pinned below
if [[ ! -x "$tools/bin/mkdocs" ]]; then
    python3 -m venv "$tools"
    "$tools/bin/pip" install --quiet --no-cache-dir --disable-pip-version-check mkdocs==1.6.1 mkdocs-material==9.7.7
fi
if [[ "${1:-build}" == serve ]]; then
    exec "$tools/bin/mkdocs" serve
fi
"$tools/bin/mkdocs" build --strict --site-dir build/site
