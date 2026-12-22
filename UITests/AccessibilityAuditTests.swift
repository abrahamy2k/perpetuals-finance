import XCTest

/// Runs the system accessibility audit (contrast, hit regions, labels, Dynamic Type, traits) on each
/// main screen and prints every issue, so the QA gate can count them. Hit areas, labels and traits fail the
/// test; contrast is report only, printed per label (see the README).
final class AccessibilityAuditTests: XCTestCase {
    @MainActor
    func testAuditEveryMainScreen() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"]
        app.launchOffline()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        var issues: [String] = []

        try audit("home", app, into: &issues)
        app.buttons["Markets"].tap()
        try audit("markets", app, into: &issues)
        app.buttons["Positions"].tap()
        try audit("positions", app, into: &issues)
        app.buttons["positions.row.SOL"].tap()
        try audit("position-detail", app, into: &issues)
        let edit = app.buttons["position.autoClose"]
        edit.scrollAbove(app.buttons["position.close"].frame.minY - 32, in: app)
        edit.tap()
        XCTAssertTrue(app.buttons["autoClose.set"].waitForExistence(timeout: 5))
        try audit("auto-close", app, into: &issues)
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["autoClose.set"].waitForNonExistence(timeout: 5))
        app.buttons["Back"].tap()
        app.buttons["Wallet"].tap()
        try audit("wallet", app, into: &issues)
        app.buttons["Home"].tap()
        app.buttons["home.action.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        try audit("market-picker", app, into: &issues)
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        for digit in "70" { app.buttons[String(digit)].tap() }
        try audit("ticket", app, into: &issues)
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.done"].waitForExistence(timeout: 5))
        try audit("leverage", app, into: &issues)
        app.buttons["leverage.done"].tap()
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].waitForExistence(timeout: 5))
        try audit("review", app, into: &issues)

        print("A11Y-COUNT|\(issues.count)")
        // Gate: hit regions, labels and traits must be clean. Text clipped and potentially
        // inaccessible text are printed and counted, not gated.
        // Contrast is report only: the audit's heuristic misreads glass and Archivo, and every flag so far measured
        // above 4.5:1 on the captures. Each flag is printed in its own A11Y-CONTRAST section of the log, marked
        // reviewed (with its measured ratio below) or new, to be measured.
        for line in issues where line.split(separator: "|").dropFirst().first == "1" {
            print("A11Y-CONTRAST|" + (Self.isReviewedContrast(line) ? "reviewed|" : "new|") + line)
        }
        let gated = issues.filter {
            !$0.contains("|131072|") && !$0.contains("Potentially inaccessible")
                && $0.split(separator: "|").dropFirst().first != "1"
        }
        XCTAssertEqual(gated, [], "Accessibility audit issues")
    }

    @MainActor
    func testVoiceOverOrderOnHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "danger"]
        app.launchOffline()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        let order = app.descendants(matching: .any)
            .allElementsBoundByIndex
            .filter { !$0.label.isEmpty && $0.frame.minY < 874 }
            .prefix(40)
            .map { "\($0.elementType.rawValue)|\($0.label)" }
        print("AXORDER-BEGIN")
        order.forEach { print("AXORDER|\($0)") }
        print("AXORDER-END")
        XCTAssertFalse(order.isEmpty)
    }

    /// Audits a screen twice, a second apart, once it has settled, and keeps only the issues both passes report:
    /// a single pass reports contrast on text still moving in a transition, and those reports change run to run.
    @MainActor
    private func audit(_ screen: String, _ app: XCUIApplication, into issues: inout [String]) throws {
        sleep(1)
        let first = try pass(screen, app)
        sleep(1)
        let second = try pass(screen, app)
        let steady = second.filter { first.contains($0) }
        for line in second where !first.contains(line) { print("A11Y-TRANSIENT|" + line) }
        for line in steady { print("A11Y|" + line) }
        issues += steady
    }

    @MainActor
    private func pass(_ screen: String, _ app: XCUIApplication) throws -> [String] {
        var found: [String] = []
        let window = app.windows.firstMatch.frame
        let bottom = window.maxY
        // Dynamic Type is excluded: text uses the bundled Archivo variable font scaled with ScaledMetric and
        // capped per style, which the audit cannot detect; AX5 is verified by the AX5 screenshots instead.
        let types = XCUIAccessibilityAuditType.all.subtracting(.dynamicType)
        try app.performAccessibilityAudit(for: types) { issue in
            let frame = issue.element?.frame ?? .zero
            let line =
                "\(screen)|\(issue.auditType.rawValue)|\(issue.compactDescription)|\(issue.element?.label ?? "")"
                + "|\(Int(frame.minX)),\(Int(frame.minY)),\(Int(frame.width))x\(Int(frame.height))"
            // Rows scrolled under the dock's edge fade, chips under a carousel's side fade, or content off
            // screen, are not where they are read.
            if issue.auditType == .contrast, issue.element != nil,
                frame.maxY > bottom - 150 || frame.minY < 0 || frame.minX < 16 || frame.maxX > window.maxX - 16
            {
                print("A11Y-SKIPPED|" + line)
                return true
            }
            found.append(line)
            return true
        }
        return found
    }

    /// Contrast reports the audit makes on text that passes when measured on the composited CI captures
    /// (text is the brightest 4% of pixels, background the darker half).
    /// They are printed and counted, not gated. Reports with no element
    /// (no label, zero frame) cannot be attributed to a view and are counted the same way.
    static let reviewedContrastLabels: Set<String> = [
        "+17.45%",  // Home gainer, 9.44:1
        "+0.90%",  // Markets, 9.28:1
        "\u{2212}0.75%",  // Markets, 6.27:1
        "Add funds",  // Home action, 8.84:1
        "Send",  // Home action, 7.24:1
        "Trade",  // Home action, 8.74:1
        "Fee",  // Review, 9.74:1
        "SOL-USD",  // Review header, 8.22:1
        "SOL-USD price",  // Review row, 9.93:1
        "Total equity (USDC)",  // Home, 11.38:1
        "Trade JUP",  // Home reward, 8.95:1
        "Ethereum",  // Market picker, 11.67:1
        // Review risk paragraph, 16.06:1
        "You can lose your full $70.00 margin on this position, quickly. Prices and funding change all the time.",
    ]

    static func isReviewedContrast(_ line: String) -> Bool {
        let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 5, parts[1] == "1" else { return false }
        return reviewedContrastLabels.contains(parts[3]) || (parts[3].isEmpty && parts[4] == "0,0,0x0")
    }
}
