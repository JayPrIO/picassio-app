#!/bin/bash
# Builds the docs website. Needs Python 3.11 or newer.
#
#   scripts/docs.sh            builds docs/ into build/site
#   scripts/docs.sh serve      shows it at http://127.0.0.1:8000 as you edit
#   scripts/docs.sh website    builds everything GitHub publishes into
#                              build/website: master, and under preview/<branch>
#                              each feature*, develop* and release* branch
#
# Optional settings, as environment variables:
#   PREVIEW=feature/x    builds docs/ as the preview of that branch
#   PYTHON               a Python that isn't called python3
#   DOCS_TOOLS           where the tools go (default: build/docs-tools)
#   GH_TOKEN             lets GitHub answer more often. The changelog comes from there
set -euo pipefail
cd "$(dirname "$0")/.."
tools="${DOCS_TOOLS:-build/docs-tools}"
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

# Builds origin/<branch> into a folder of the website. Steps are joined with &&
# because `set -e` doesn't stop a function whose result is being checked.
add_branch() {
    local branch="$1" folder="$2" preview="$3"
    local copy="build/branches/$branch"
    echo "== $branch"
    git worktree add --quiet --force --detach "$copy" "origin/$branch" &&
        PREVIEW="$preview" DOCS_TOOLS="$PWD/build/docs-tools" "$copy/scripts/docs.sh" &&
        mkdir -p "$folder" &&
        cp -R "$copy/build/site/." "$folder/"
}

case "${1:-build}" in
    serve)
        "$tools/bin/python" scripts/changelog.py
        exec "$tools/bin/zensical" serve --dev-addr 127.0.0.1:8000
        ;;
    website)
        rm -rf build/website build/branches
        git worktree prune
        add_branch master build/website ""
        # Only plain names, because they end up in addresses and settings.
        branches="$(git for-each-ref --format='%(refname:lstrip=3)' refs/remotes/origin | grep -E '^(feature|develop|release)[A-Za-z0-9._/-]*$' || true)"
        for branch in $branches; do
            # One broken branch mustn't keep the others from being published.
            add_branch "$branch" "build/website/preview/$branch" "$branch" ||
                echo "::warning::The docs of $branch couldn't be built, so they have no preview."
        done
        rm -rf build/branches
        git worktree prune
        ;;
    build)
        "$tools/bin/python" scripts/changelog.py
        config=zensical.toml
        if [[ -n "${PREVIEW:-}" ]]; then
            # The same site at another address. overrides/main.html adds a notice.
            config=zensical.preview.toml
            trap 'rm -f zensical.preview.toml' EXIT
            sed -E -e "s#^(site_url = \".*)\"#\1preview/$PREVIEW/\"#" -e "s#^edit_uri = .*#edit_uri = \"edit/$PREVIEW/docs/\"#" zensical.toml > "$config"
            printf '\n[project.extra]\npreview = "%s"\n' "$PREVIEW" >> "$config"
        fi
        "$tools/bin/zensical" build --clean --strict --config-file "$config"
        ;;
    *)
        echo "error: unknown command '$1'. Use serve or website, or nothing to build." >&2
        exit 1
        ;;
esac
