#!/bin/sh
# Copies the shared test vectors into the package's test resources.
#
#   scripts/sync-vectors.sh            copy ../shared/test-vectors.json into the package
#   scripts/sync-vectors.sh --check    exit 1 if the copy differs from ../shared/test-vectors.json
#
# The shared file lives next to this repository (perpetuals/shared). Pass another path as the
# last argument to use a different source. Without a source, --check reports that it was skipped.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
copy="$root/Packages/PerpetualsKit/Tests/TradingCoreTests/Vectors/test-vectors.json"

mode=sync
if [ "${1:-}" = "--check" ]; then
    mode=check
    shift
fi
source=${1:-"$root/../shared/test-vectors.json"}

if [ ! -f "$source" ]; then
    if [ "$mode" = check ]; then
        echo "Skipped: no shared vectors at $source"
        exit 0
    fi
    echo "No shared vectors at $source" >&2
    exit 1
fi

if [ "$mode" = check ]; then
    if cmp -s "$source" "$copy"; then
        echo "The vectors copy matches $source"
        exit 0
    fi
    echo "The vectors copy is stale. Run scripts/sync-vectors.sh" >&2
    exit 1
fi

cp "$source" "$copy"
echo "Copied $source"
