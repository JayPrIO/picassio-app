#!/bin/bash
# Builds the website from docs/ into build/site. `scripts/docs.sh serve` shows
# it at http://127.0.0.1:8000 and updates as you edit.
#
# Needs Python 3.11 or newer. PYTHON names one that isn't called python3.
set -euo pipefail
cd "$(dirname "$0")/.."
tools=build/docs-tools
python="${PYTHON:-python3}"
# Installs the tools the first time, and again when their versions change.
if ! cmp -s scripts/requirements.txt "$tools/requirements.txt"; then
    if ! "$python" -c 'import sys; sys.exit(sys.version_info < (3, 11))'; then
        echo "error: the website needs Python 3.11 or newer. Try: brew install python" >&2
        exit 1
    fi
    rm -rf "$tools"
    "$python" -m venv "$tools"
    # Ready-made packages only, so installing one never runs its code.
    "$tools/bin/pip" install --quiet --no-cache-dir --disable-pip-version-check --only-binary=:all: -r scripts/requirements.txt
    cp scripts/requirements.txt "$tools/"
fi
if [[ "${1:-build}" == serve ]]; then
    exec "$tools/bin/zensical" serve --dev-addr 127.0.0.1:8000
fi
"$tools/bin/zensical" build --clean --strict
