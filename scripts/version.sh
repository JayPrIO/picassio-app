#!/bin/bash
# Prints the version to publish for a branch or tag, or nothing if it shouldn't
# be published. x.y.z comes from the VERSION file; n counts up from 1.
#
#   branch feature*   nothing         branch master*          x.y.z-stable.n
#   branch develop*   x.y.z-canary.n  tag x.y.z, on master*   x.y.z
#   branch release*   x.y.z-beta.n
#
# Usage: scripts/version.sh branch|tag <name>
set -euo pipefail
cd "$(dirname "$0")/.."
kind="$1" name="$2"
fail() { echo "error: $*" >&2; exit 1; }

base="$(<VERSION)"
[[ "$base" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || fail "VERSION must look like 1.2.3, not '$base'."

if [[ "$kind" == tag ]]; then
    [[ "$name" == "$base" ]] || fail "tag $name doesn't match VERSION, which says $base."
    [[ -n "$(git branch --remotes --contains HEAD --list 'origin/master*')" ]] || fail "tag $name isn't on a master branch."
    echo "$name"
    exit
fi

case "$name" in
    develop*) channel=canary ;;
    release*) channel=beta ;;
    master*) channel=stable ;;
    *) exit 0 ;;
esac
if git rev-parse --quiet --verify "refs/tags/$base" >/dev/null; then
    # The tag's own run publishes this commit.
    [[ "$(git rev-parse "refs/tags/$base^{commit}")" == "$(git rev-parse HEAD)" ]] && exit 0
    fail "$base is already released. Raise the number in VERSION."
fi
last="$(git tag --list "$base-$channel.*" | sed 's/.*\.//' | sort -n | tail -1)"
echo "$base-$channel.$((${last:-0} + 1))"
