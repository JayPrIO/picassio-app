#!/bin/bash
# Builds the website from docs/ into build/site. `scripts/docs.sh serve` shows
# it at http://127.0.0.1:8000 and updates as you edit.
set -euo pipefail
cd "$(dirname "$0")/.."
tools=build/docs-tools
export NO_MKDOCS_2_WARNING=1 # the version is pinned in requirements.txt
# Installs the tools the first time, and again when their versions change.
if ! cmp -s scripts/requirements.txt "$tools/requirements.txt"; then
    rm -rf "$tools"
    python3 -m venv "$tools"
    # Ready-made packages only, so installing one never runs its code.
    "$tools/bin/pip" install --quiet --no-cache-dir --disable-pip-version-check --only-binary=:all: -r scripts/requirements.txt
    cp scripts/requirements.txt "$tools/"
fi
if [[ "${1:-build}" == serve ]]; then
    exec "$tools/bin/mkdocs" serve
fi
"$tools/bin/mkdocs" build --strict --site-dir build/site
