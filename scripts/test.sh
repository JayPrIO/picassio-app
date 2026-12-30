#!/bin/bash
# Runs the automated tests. Extra arguments go to `swift test`.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh
# Incremental builds with the Command Line Tools sometimes lose track of the
# Testing macros ("plugin for module 'TestingMacros' not found"), so name them.
plugins="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
flags=()
[[ -d "$plugins" ]] && flags=(-Xswiftc -plugin-path -Xswiftc "$plugins")
swift test ${flags[@]+"${flags[@]}"} "$@"
