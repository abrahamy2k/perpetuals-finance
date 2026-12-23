#!/bin/bash
# Records the films: each shot of UITests/FilmTests.swift, as many takes as asked. Runs on a Mac with Xcode 26.6 after
# `xcodegen generate`, with the Simulator booted and its status bar at 9:41, as the CI job leaves it.
#
#   SIMULATOR_UDID=... OUT=films TAKES=3 scripts/record-films.sh                    every shot
#   SIMULATOR_UDID=... OUT=films TAKES=1 scripts/record-films.sh testLeverageSOL    one
#
# With STOP_AT, a Unix time in seconds, no take starts when less than a minute is left.
# A take is good only when its test passes: the test reads every figure of the shot. Fails when a shot has no good take.
set -euo pipefail
cd "$(dirname "$0")/.."
shots=("$@")
if [ ${#shots[@]} -eq 0 ]; then
    shots=(testLeverageSOL testLeverageBTC testAddMargin testOpensSafe testOpensDanger)
fi
mkdir -p "$OUT"
project=(-project Perpetuals.xcodeproj -scheme Films -destination "id=$SIMULATOR_UDID" CODE_SIGNING_ALLOWED=NO)

xcodebuild build-for-testing "${project[@]}"

failed=()
for shot in "${shots[@]}"; do
    good=0
    for take in $(seq 1 "${TAKES:-1}"); do
        if [ -n "${STOP_AT:-}" ] && [ $((STOP_AT - $(date +%s))) -lt 60 ]; then
            echo "No time left for $shot take $take"
            break
        fi
        clip="$OUT/$shot-$take.mp4"
        log="$OUT/$shot-$take.log"
        xcrun simctl io "$SIMULATOR_UDID" recordVideo --codec h264 --mask ignored --force "$clip" 2> "$log.recorder" &
        recorder=$!
        # It says when the first frame is in: no fixed wait.
        for _ in $(seq 1 100); do
            grep -q "Recording started" "$log.recorder" && break
            sleep 0.2
        done
        echo "FILM-MARK recording $(python3 -c 'import time; print(time.time())')" > "$log"
        figures=wrong
        if TEST_RUNNER_FILM=1 xcodebuild test-without-building "${project[@]}" \
            -only-testing:"PerpetualsUITests/FilmTests/$shot" >> "$log" 2>&1; then
            figures=right
            good=$((good + 1))
        fi
        kill -INT "$recorder"
        wait "$recorder" || true
        echo "$shot take $take: figures $figures, $(stat -f %z "$clip" || echo 0) bytes"
        grep -E "FILM-MARK|error:" "$log" || true
    done
    [ "$good" -gt 0 ] || failed+=("$shot")
done
if [ ${#failed[@]} -gt 0 ]; then
    echo "No good take: ${failed[*]}" >&2
    exit 1
fi
