#!/bin/sh
# The app's asset catalog carries copies of the licensed coin marks in Resources/CoinIcons.
# Fails when a copy is missing or differs from its source, so the catalog never drifts from
# the files that SOURCES.md and LICENSE describe.
set -eu
cd "$(dirname "$0")/.."
status=0
for source in Resources/CoinIcons/*.svg; do
    name=$(basename "$source" .svg)
    copy="App/Assets.xcassets/Coin/$name.imageset/$name.svg"
    if ! cmp -s "$source" "$copy"; then
        echo "Coin mark out of sync: $copy" >&2
        status=1
    fi
done
exit "$status"
