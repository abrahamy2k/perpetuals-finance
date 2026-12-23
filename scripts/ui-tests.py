#!/usr/bin/env python3
"""The UI tests in groups, the most useful first, so a run that is short of time loses the least.

    scripts/ui-tests.py check          every test belongs to exactly one group (Linux, in CI)
    scripts/ui-tests.py list           the groups, in order
    scripts/ui-tests.py run screens    runs one group; needs a Mac, and the tests already built

`run` reads three variables: SIMULATOR_UDID; OUT, the folder it writes to; and STOP_AT, the second (Unix time) at which
it stops, which may be missing. It stops in good order, so what has been tested by then keeps its results and captures.
It passes only when every test of the group ran and passed.
"""

import json
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# A class, or one test of a class. A test named by itself leaves the group of its class.
GROUPS = {
    # One capture of each screen that is looked at before anything else.
    "look": [
        "HomeScreenshotTests/testDefault",
        "PositionsFlowTests/testListDetailAndCloseHalf",
        "PositionsFlowTests/testOpenedResultViewsThePosition",
        "PositionsFlowTests/testClosingInFullHasAnEnding",
        "TradeFlowTests/testSOLLongToLeverageMax",
        "TradeFlowTests/testBTCFromThePlusReachesDanger",
        "OpeningTests/testDangerOpensAndLeadsToItsPosition",
        "OpeningTests/testTheHoldInDangerAsItFills",
        "AutoCloseChartTests/testLinesThatAreClose",
        "RewardsAndScrollTests/testAddMarginFromDangerToSafe",
        "EndingsTests/testALiquidationOnItsOwnScreen",
        "SendFlowTests/testSendTwoHundredFifty",
        "SplashTests/testSplashOnScreen",
        "FieldTests/testTheFieldStaysWhileContentMoves",
    ],
    "screens": ["EndingsTests", "EventsOverSheetsTests", "OpeningTests", "LivePricesTests", "SplashTests"],
    "trade": ["TradeFlowTests", "AutoCloseChartTests", "PriceChartTests", "LargeTextTests"],
    "positions": ["PositionsFlowTests", "AddMarginCloseAndNoticesTests", "HomeScreenshotTests"],
    "accessibility": ["AccessibilityAuditTests"],
    "send": ["SendFlowTests", "StaleSheetsTests", "PendingDelayedAndAwayTests"],
    "browse": ["RewardsAndScrollTests", "MarketsWalletTests", "FeedAndTriggerTests", "HomeMarketLinksTests"],
}
# Recorded by scripts/record-films.sh, never run as tests.
NOT_TESTS = {"FilmTests"}
# The package tests that need SwiftUI, which Linux does not have. They take a second, so they ride with this group.
PACKAGE_TESTS = {"accessibility": ["DesignSystemTests"]}

# Below this a group is not started: Xcode alone takes about 15 seconds to begin.
LEAST_SECONDS = 45
# What Xcode is given to write its results once it has been asked to stop.
SECONDS_TO_FINISH = 45
# A UI test prints every step it takes. With nothing printed for this long, Xcode or the Simulator hangs.
LONGEST_SILENCE = 270


def tests_by_class():
    """Every UI test in the sources, by class."""
    found = {}
    for path in sorted((ROOT / "UITests").glob("*.swift")):
        name = None
        for line in path.read_text().splitlines():
            if match := re.match(r"(?:final )?class (\w+): XCTestCase", line):
                name = match.group(1)
                found[name] = []
            elif name and (match := re.match(r"    func (test\w+)\(", line)):
                found[name].append(match.group(1))
    return {name: tests for name, tests in found.items() if name not in NOT_TESTS}


def named_alone():
    return {entry for entries in GROUPS.values() for entry in entries if "/" in entry}


def tests_of(group):
    """The tests of a group, as Class/test."""
    classes = tests_by_class()
    tests = []
    for entry in GROUPS[group]:
        if "/" in entry:
            tests.append(entry)
        else:
            tests += [f"{entry}/{test}" for test in classes.get(entry, []) if f"{entry}/{test}" not in named_alone()]
    return tests


def check():
    every = {f"{name}/{test}" for name, tests in tests_by_class().items() for test in tests}
    grouped = [test for group in GROUPS for test in tests_of(group)]
    problems = [f"In no group: {test}" for test in sorted(every - set(grouped))]
    problems += [f"Not in the sources: {test}" for test in sorted(set(grouped) - every)]
    problems += [f"In two groups: {test}" for test in sorted({test for test in grouped if grouped.count(test) > 1})]
    problems += [
        f"No such class: {entry}"
        for entries in GROUPS.values()
        for entry in entries
        if "/" not in entry and entry not in tests_by_class()
    ]
    for problem in problems:
        print(problem, file=sys.stderr)
    if not problems:
        print(f"{len(every)} UI tests in {len(GROUPS)} groups")
    return 1 if problems else 0


def command(group, results):
    arguments = [
        "xcodebuild", "test-without-building",
        "-project", "Perpetuals.xcodeproj", "-scheme", "Perpetuals",
        "-destination", f"id={os.environ['SIMULATOR_UDID']}",
        "-resultBundlePath", str(results),
        "-parallel-testing-enabled", "NO",
        # A test that hangs is stopped and the next one goes on. The longest takes under two and a half minutes.
        "-test-timeouts-enabled", "YES",
        "-default-test-execution-time-allowance", "240",
        "-maximum-test-execution-time-allowance", "240",
    ]  # fmt: skip
    # Without this Xcode spends minutes on a system report after a failure.
    options = subprocess.run(["xcodebuild", "-help"], capture_output=True, text=True, check=False)
    if "-collect-test-diagnostics" in options.stdout + options.stderr:
        arguments += ["-collect-test-diagnostics", "never"]
    for entry in GROUPS[group]:
        arguments.append(f"-only-testing:PerpetualsUITests/{entry}")
    # Skipped only where its class is asked for: elsewhere it is the one test asked for.
    for entry in sorted(named_alone() - set(GROUPS[group])):
        if entry.split("/")[0] in GROUPS[group]:
            arguments.append(f"-skip-testing:PerpetualsUITests/{entry}")
    arguments += [f"-only-testing:{target}" for target in PACKAGE_TESTS.get(group, [])]
    return arguments + ["CODE_SIGNING_ALLOWED=NO"]


def run_until(arguments, log, stop_at):
    """Runs the tests and copies what they print to the log and the screen. True when there was no time to finish."""
    # Its own process group, and a file and not a pipe, so nothing Xcode leaves running can hold this script.
    with open(log, "wb") as output:
        tests = subprocess.Popen(arguments, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
    cut = False
    with open(log, "rb") as printed:
        heard = time.time()
        while tests.poll() is None:
            if news := printed.read():
                heard = time.time()
                sys.stdout.buffer.write(news)
                sys.stdout.flush()
            if (stop_at and time.time() >= stop_at) or time.time() - heard > LONGEST_SILENCE:
                cut = True
                break
            time.sleep(0.5)
        if cut:
            for stop, seconds in [(signal.SIGINT, SECONDS_TO_FINISH), (signal.SIGKILL, 5)]:
                os.killpg(tests.pid, stop)
                try:
                    tests.wait(timeout=seconds)
                    break
                except subprocess.TimeoutExpired:
                    continue
        sys.stdout.buffer.write(printed.read())
        sys.stdout.flush()
    return cut


def keep_results(group, results, folder):
    """The captures and the summary out of the result bundle, and a small copy of the captures in what is printed."""
    captures = folder / "captures"
    captures.mkdir(exist_ok=True)
    if not results.exists():
        print("No result bundle", flush=True)
        return
    tool = ["xcrun", "xcresulttool"]
    with open(folder / "summary.json", "w") as summary:
        subprocess.run([*tool, "get", "test-results", "summary", "--path", results], stdout=summary, check=False)
    subprocess.run([*tool, "export", "attachments", "--path", results, "--output-path", captures], check=False)
    small = folder.parent / f"{group}-small"
    small.mkdir(exist_ok=True)
    for picture in sorted(captures.glob("*.png")):
        subprocess.run(
            ["sips", "-s", "format", "jpeg", "-s", "formatOptions", "70", "-Z", "1311", picture,
             "--out", small / f"{picture.stem}.jpg"],
            stdout=subprocess.DEVNULL, check=False,
        )  # fmt: skip
    if (captures / "manifest.json").exists():
        (small / "manifest.json").write_bytes((captures / "manifest.json").read_bytes())
    # For review tools that can read logs but not artifacts.
    print("SCREENSHOTS-BEGIN", flush=True)
    subprocess.run(["sh", "-c", 'tar -czf - -C "$0" . | base64 | fold -w 76', small], check=False)
    print("SCREENSHOTS-END", flush=True)


def run(group):
    expected = tests_of(group)
    stop_at = float(os.environ.get("STOP_AT") or 0)
    folder = Path(os.environ["OUT"]).resolve() / group
    folder.mkdir(parents=True, exist_ok=True)
    results = folder.parent / f"{group}.xcresult"
    log = folder / "test.log"

    if stop_at and stop_at - time.time() < LEAST_SECONDS:
        log.write_text("")
        cut = True
    else:
        cut = run_until(command(group, results), log, stop_at)
        keep_results(group, results, folder)

    ended = dict(
        (f"{name}/{test}", (outcome, float(seconds)))
        for name, test, outcome, seconds in re.findall(
            r"Test Case '-\[PerpetualsUITests\.(\w+) (\w+)\]' (passed|failed|skipped) \(([\d.]+) seconds\)",
            log.read_text(errors="replace"),
        )
    )
    report = {
        "group": group,
        "outOfTime": cut,
        "passed": [test for test in expected if ended.get(test, ("",))[0] == "passed"],
        "failed": [test for test in expected if ended.get(test, ("",))[0] == "failed"],
        "notRun": [test for test in expected if ended.get(test, ("",))[0] not in ("passed", "failed")],
        "seconds": {test: ended[test][1] for test in expected if test in ended},
    }
    (folder / "report.json").write_text(json.dumps(report, indent=2) + "\n")
    lines = [f"{group}: {len(report['passed'])} of {len(expected)} passed" + (", out of time" if cut else "")]
    lines += [f"* Failed: {test}" for test in report["failed"]]
    lines += [f"* Not run: {test}" for test in report["notRun"]]
    print("\n".join(lines), flush=True)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a") as page:
            page.write("\n".join([f"**{lines[0]}**", "", *lines[1:], "", ""]))

    # When none of the first group passes it is the app or the Simulator: nothing after it is worth its price.
    if group == next(iter(GROUPS)) and not report["passed"] and (following := os.environ.get("GITHUB_ENV")):
        with open(following, "a") as variables:
            variables.write("STOP_AT=1\n")

    # The package tests have no line above, so a failure of theirs is looked for by itself.
    package_failed = re.search(r"Test Case '-\[(?!PerpetualsUITests)\S+ \w+\]' failed", log.read_text(errors="replace"))
    return 0 if len(report["passed"]) == len(expected) and not package_failed else 1


def main():
    arguments = sys.argv[1:]
    if arguments == ["check"]:
        return check()
    if arguments == ["list"]:
        for group in GROUPS:
            print(f"{group}: {len(tests_of(group))} tests")
        return 0
    if len(arguments) == 2 and arguments[0] == "run" and arguments[1] in GROUPS:
        return run(arguments[1])
    print(__doc__, file=sys.stderr)
    return 2


sys.exit(main())
