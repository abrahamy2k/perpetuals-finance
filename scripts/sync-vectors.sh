#!/bin/sh
# Copies the shared test vectors and the venue fixtures into the package's test resources.
#
#   scripts/sync-vectors.sh            copy ../shared/test-vectors.json and ../shared/fixtures into the package
#   scripts/sync-vectors.sh --check    exit 1 if a copy differs from ../shared
#
# The shared files live next to this repository (perpetuals/shared). Pass another shared folder as the
# last argument to use a different source. Without a source, --check reports that it was skipped.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
tests="$root/Packages/PerpetualsKit/Tests/TradingCoreTests"
copy="$tests/Vectors/test-vectors.json"
fixtures="$tests/Fixtures"

mode=sync
if [ "${1:-}" = "--check" ]; then
    mode=check
    shift
fi
shared=${1:-"$root/../shared"}
source="$shared/test-vectors.json"

if [ ! -f "$source" ]; then
    if [ "$mode" = check ]; then
        echo "Skipped: no shared vectors at $source"
        exit 0
    fi
    echo "No shared vectors at $source" >&2
    exit 1
fi

if [ "$mode" = check ]; then
    status=0
    if cmp -s "$source" "$copy"; then
        echo "The vectors copy matches $source"
    else
        echo "The vectors copy is stale. Run scripts/sync-vectors.sh" >&2
        status=1
    fi
    if [ -d "$shared/fixtures" ]; then
        if diff -r "$shared/fixtures" "$fixtures" >/dev/null 2>&1; then
            echo "The fixtures copy matches $shared/fixtures"
        else
            echo "The fixtures copy is stale. Run scripts/sync-vectors.sh" >&2
            status=1
        fi
    fi
    exit $status
fi

cp "$source" "$copy"
echo "Copied $source"
if [ -d "$shared/fixtures" ]; then
    mkdir -p "$fixtures"
    cp -R "$shared/fixtures/." "$fixtures/"
    echo "Copied $shared/fixtures"
fi
