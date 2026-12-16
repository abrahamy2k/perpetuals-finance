#!/bin/sh
# Keeps the package's copies of the shared test vectors and venue fixtures, and their checksums.
#
#   scripts/sync-vectors.sh [shared-folder]          copy test-vectors.json and fixtures/ from the shared
#                                                    folder (default ../shared), then record their SHA-256
#   scripts/sync-vectors.sh --check [shared-folder]  verify the copies against the recorded SHA-256; when
#                                                    the shared folder exists, also verify they match it
#
# --check never skips: CI runs it without the shared folder and still verifies every copied file
# against Tests/TradingCoreTests/SHA256SUMS, which records the hashes published with the vectors.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
tests="$root/Packages/PerpetualsKit/Tests/TradingCoreTests"
sums="$tests/SHA256SUMS"

mode=sync
if [ "${1:-}" = "--check" ]; then
    mode=check
    shift
fi
shared=${1:-"$root/../shared"}
if [ -f "$shared" ]; then
    echo "Pass the shared folder, not a file: $shared" >&2
    exit 2
fi

hash() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$@"; else shasum -a 256 "$@"; fi
}

# The copied files, relative to the test target, in a stable order.
copied() {
    (cd "$tests" && { echo "Vectors/test-vectors.json"; find Fixtures -type f | LC_ALL=C sort; })
}

if [ "$mode" = sync ]; then
    if [ ! -f "$shared/test-vectors.json" ] || [ ! -d "$shared/fixtures" ]; then
        echo "No shared vectors and fixtures in $shared" >&2
        exit 1
    fi
    cp "$shared/test-vectors.json" "$tests/Vectors/test-vectors.json"
    rm -rf "$tests/Fixtures"
    mkdir -p "$tests/Fixtures"
    cp -R "$shared/fixtures/." "$tests/Fixtures/"
    (cd "$tests" && copied | while read -r file; do hash "$file"; done) >"$sums"
    echo "Copied the vectors and fixtures from $shared and recorded their SHA-256 in $sums"
    exit 0
fi

status=0
if [ ! -f "$sums" ]; then
    echo "Missing $sums. Run scripts/sync-vectors.sh" >&2
    exit 1
fi
recorded=$(cut -d' ' -f3- "$sums")
present=$(copied)
if [ "$recorded" != "$present" ]; then
    echo "The copied files do not match the files recorded in $sums" >&2
    status=1
fi
while read -r expected file; do
    file=${file# }
    if [ ! -f "$tests/$file" ]; then
        echo "Missing $file" >&2
        status=1
        continue
    fi
    actual=$(hash "$tests/$file" | cut -d' ' -f1)
    if [ "$actual" != "$expected" ]; then
        echo "SHA-256 mismatch for $file: $actual, recorded $expected" >&2
        status=1
    fi
done <"$sums"
[ $status -eq 0 ] && echo "The vectors and fixtures copies match their recorded SHA-256"

if [ -f "$shared/test-vectors.json" ]; then
    if cmp -s "$shared/test-vectors.json" "$tests/Vectors/test-vectors.json" \
        && diff -r "$shared/fixtures" "$tests/Fixtures" >/dev/null 2>&1; then
        echo "The copies also match $shared"
    else
        echo "The copies differ from $shared. Run scripts/sync-vectors.sh" >&2
        status=1
    fi
fi
exit $status
