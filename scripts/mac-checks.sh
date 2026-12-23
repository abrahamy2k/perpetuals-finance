#!/bin/sh
# Everything on a Mac: the checks and core tests of the Linux jobs, and the build and UI tests of the macOS one.
# Needs Xcode 26.6 (iOS 26 SDK) and XcodeGen 2.49.1 on the PATH. Writes everything to ./mac-checks/.
#
#   scripts/mac-checks.sh            build, every test, the accessibility audit, the captures
#   scripts/mac-checks.sh audit      the accessibility audit tests only
set -eu
cd "$(dirname "$0")/.."
OUT="$PWD/mac-checks"
PACKAGE_PATH="Packages/PerpetualsKit"
rm -rf "$OUT"
mkdir -p "$OUT/captures"

echo "== Checks"
scripts/sync-vectors.sh --check
scripts/check-coin-assets.sh
scripts/check-danger-colour.sh
scripts/check-ui-tests-offline.sh
swiftlint lint --strict
swift format lint --strict --recursive App UITests "$PACKAGE_PATH/Sources" "$PACKAGE_PATH/Tests"

echo "== Project"
xcodegen --version | grep -q "2.49.1"
xcodegen generate

echo "== Core tests on macOS"
swift test --package-path "$PACKAGE_PATH" --parallel

echo "== Simulator"
# iPhone 17 Pro is 402 x 874 pt, the size of the Figma frames; any iPhone when it is missing.
UDID=$(xcrun simctl list devices available --json | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
phones = [d for runtime, items in devices.items() if "iOS" in runtime for d in items if d["name"].startswith("iPhone")]
exact = [d for d in phones if d["name"] == "iPhone 17 Pro"]
print((exact or phones)[0]["udid"])')
xcrun simctl list devices | grep "$UDID" > "$OUT/device.txt"
# The status bar reads 9:41 with full bars in every capture.
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 \
    --cellularBars 4 --wifiBars 3

echo "== Build"
xcodebuild build -project Perpetuals.xcodeproj -scheme Perpetuals -destination "id=$UDID" \
    CODE_SIGNING_ALLOWED=NO | tee "$OUT/build.log" | grep -E "error:|warning:|BUILD" || true

ONLY=""
if [ "${1:-}" = "audit" ]; then
    ONLY="-only-testing:PerpetualsUITests/AccessibilityAuditTests"
fi

echo "== Tests (unit, UI and the accessibility audit)"
set +e
# shellcheck disable=SC2086
xcodebuild test -project Perpetuals.xcodeproj -scheme Perpetuals -destination "id=$UDID" $ONLY \
    -resultBundlePath "$OUT/Tests.xcresult" CODE_SIGNING_ALLOWED=NO > "$OUT/test.log" 2>&1
STATUS=$?
set -e
grep -E "Test Suite .* (passed|failed)|error:|Executed" "$OUT/test.log" | tail -40

echo "== Captures"
xcrun xcresulttool export attachments --path "$OUT/Tests.xcresult" --output-path "$OUT/captures"
ls "$OUT/captures" | sed -n '1,200p' > "$OUT/captures.txt"
echo "Results: $OUT (test.log, Tests.xcresult, captures/, captures.txt, device.txt)"
exit "$STATUS"
