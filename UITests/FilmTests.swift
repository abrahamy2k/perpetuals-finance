import XCTest

/// The films of the app, one test per shot, so every take is the same hand.
///
/// They belong to the Films scheme and are skipped unless FILM=1, so no other run pays for them.
/// `scripts/record-films.sh` runs one at a time while the Simulator is recorded. Nothing is looked up while something
/// moves: every place is read at rest, before the shot, and touched by
/// its coordinates. What a shot must read is checked at rest too, and a take that reads anything else fails.
///
/// The prices are the venue's of 22 December 2026, held still.
final class FilmTests: XCTestCase {
    // MARK: Leverage

    /// SOL, long: 5X Safe, 14X where Caution begins, 20X the most SOL allows.
    @MainActor
    func testLeverageSOL() throws {
        let app = try launch()
        let ruler = try openLeverage("SOL", in: app)
        let hand = Hand(app: app, on: ruler)
        // Once off camera, so the ruler and the figure's three widths have been drawn before.
        hand.drag(steps: 9, speed: 400)
        try reads("14X", ruler)
        app.buttons["leverage.chip.5X"].tap()
        rest(1.5)
        try reads("5X", ruler)

        mark("start")
        rest(1.5)
        hand.drag(steps: 7, speed: 320)
        rest(0.6)
        // Slowly over 14X: the step is the shot.
        hand.drag(steps: 2, speed: 80)
        rest(1.6)
        try reads("14X", ruler, and: "4.7%", "Caution")
        hand.drag(steps: 6, speed: 280)
        rest(1.8)
        mark("end")
        try reads("20X", ruler, and: "2.5%", "Caution")
        rest(1)
    }

    /// BTC, long: 32X, where Danger begins, then back to 5X.
    @MainActor
    func testLeverageBTC() throws {
        let app = try launch()
        let ruler = try openLeverage("BTC", in: app)
        let hand = Hand(app: app, on: ruler)
        let five = hand.place(of: app.buttons["leverage.chip.5X"])
        app.buttons["leverage.chip.Max"].tap()
        rest(1.5)
        hand.drag(steps: -6, speed: 320)
        rest(1)
        hand.drag(steps: -6, speed: 320)
        rest(1.5)
        try reads("28X", ruler, and: "Caution")

        mark("start")
        rest(1.2)
        hand.drag(steps: 2, speed: 160)
        rest(0.4)
        hand.drag(steps: 2, speed: 80)
        rest(1.8)
        try reads("32X", ruler, and: "1.8%", "Danger")
        hand.tap(five)
        rest(1.8)
        mark("end")
        try reads("5X", ruler, and: "18.9%")
        rest(1)
    }

    // MARK: Add margin

    /// DOGE falls to 1.5% from liquidation, by script. $74 takes it to Safe and the figure widens.
    @MainActor
    func testAddMargin() throws {
        let app = try launch(["-fixture-move", "DOGE=0.046050", "-fixture-after", "2"])
        app.buttons["Positions"].tap()
        let row = app.buttons["positions.row.DOGE"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.waitForLabel(containing: "1.5%", timeout: 10), row.label)
        // The card has taken its form.
        rest(1.5)
        row.tap()
        let add = app.buttons["position.addMargin"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.waitUntilSettled()
        let hand = Hand(app: app, on: add)
        let addMargin = hand.place(of: add)

        // The sheet once off camera, chosen and closed: nothing is sent.
        add.tap()
        let chip = app.buttons["addMargin.chip.Reach Safe"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        chip.waitUntilSettled()
        XCTAssertEqual(chip.label, "Reach Safe $74")
        let before = hand.place(of: chip)
        chip.tap()
        rest(1.2)
        // The sheet keeps one height, so Add stays here.
        let confirm = app.buttons["addMargin.confirm"]
        XCTAssertEqual(confirm.label, "Add $74")
        let send = hand.place(of: confirm)
        // The sheet's own cross: the position under it has a button with the same label.
        app.buttons.matching(NSPredicate(format: "label == 'Close' AND identifier != 'position.close'"))
            .firstMatch.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        rest(1)

        mark("start")
        rest(1.2)
        hand.tap(addMargin)
        rest(1.6)
        hand.tap(before)
        rest(1.8)
        hand.tap(send)
        // 1.2 s of "Adding…", which the app waits for its answer, then the result: 0.86 s to its last step.
        rest(4.2)
        mark("result at rest")
        XCTAssertEqual(app.descendants(matching: .any)["addMargin.change"].label, "1.5% to 5.5% to liquidation, Safe")
        hand.tap(hand.place(of: app.buttons["addMargin.done"]))
        rest(1.8)
        mark("end")
        rest(0.5)
    }

    // MARK: A position opens

    /// SOL, long 5X, Safe: a tap, then a long draw.
    @MainActor
    func testOpensSafe() throws {
        let app = try launch()
        // The example account holds a SOL long: with it, Review says so right above the button.
        closeExample("SOL", in: app)
        openOnce("BTC", in: app)
        let confirm = try review("SOL", chip: "5X", in: app)
        XCTAssertEqual(confirm.label, "Open long \u{00B7} $70")
        XCTAssertFalse(app.descendants(matching: .any)["review.secondPosition"].exists)
        let hand = Hand(app: app, on: confirm)
        let open = hand.place(of: confirm)
        rest(1)

        mark("start")
        rest(1.2)
        hand.tap(open)
        rest(Self.untilTheResultRests)
        mark("end")
        try readsResult("17.9% to liquidation, Safe", in: app)
        rest(0.5)
    }

    /// BTC, long 40X, Danger: the same button is held until it fills, then the draw is a jab.
    @MainActor
    func testOpensDanger() throws {
        let app = try launch()
        openOnce("SOL", in: app)
        let confirm = try review("BTC", chip: "Max", in: app)
        XCTAssertEqual(confirm.label, "Hold to open long \u{00B7} $70")
        XCTAssertFalse(app.descendants(matching: .any)["review.secondPosition"].exists)
        let hand = Hand(app: app, on: confirm)
        let open = hand.place(of: confirm)
        rest(1)

        mark("start")
        rest(1.2)
        // It sends at 0.7 s; the finger lifts a little after.
        hand.hold(open, for: 0.95)
        rest(Self.untilTheResultRests)
        mark("end")
        try readsResult("1.2% to liquidation, Danger", in: app)
        rest(0.5)
    }

    /// 1.2 s for the answer, about half a second for Review to leave, 0.87 s at most for the draw, then 1.6 s to read.
    private static let untilTheResultRests: TimeInterval = 4.2

    @MainActor
    private func readsResult(_ text: String, in app: XCUIApplication) throws {
        let reading = app.descendants(matching: .any)["result.toLiquidation"]
        XCTAssertTrue(reading.exists)
        XCTAssertEqual(reading.label, text)
    }

    /// Off camera: a position opened in another market, so the result has been drawn before the shot.
    @MainActor
    private func openOnce(_ ticker: String, in app: XCUIApplication) {
        openTicket(ticker, in: app)
        app.buttons["ticket.review"].tap()
        let confirm = app.buttons["review.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.waitUntilSettled()
        confirm.tap()
        let done = app.buttons["result.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        rest(1.5)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["dock.trade"].waitForExistence(timeout: 5))
        rest(0.5)
    }

    /// Off camera: one of the example positions is closed in full.
    @MainActor
    private func closeExample(_ ticker: String, in app: XCUIApplication) {
        app.buttons["Positions"].tap()
        let row = app.buttons["positions.row.\(ticker)"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.waitUntilSettled()
        row.tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        app.buttons["position.close"].tap()
        let all = app.buttons["close.chip.100%"]
        XCTAssertTrue(all.waitForExistence(timeout: 5))
        all.tap()
        app.buttons["close.confirm"].tap()
        let done = app.buttons["closed.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.waitUntilSettled()
        done.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        rest(0.5)
    }

    // MARK: Getting there

    @MainActor
    private func launch(_ extra: [String] = []) throws -> XCUIApplication {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FILM"] == "1", "Films are recorded by hand")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard", "-prices", "snapshot"] + extra
        app.launchOffline()
        XCTAssertTrue(app.buttons["dock.trade"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func openTicket(_ ticker: String, in app: XCUIApplication) {
        app.buttons["dock.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.\(ticker)"].waitForExistence(timeout: 5))
        app.buttons["picker.market.\(ticker)"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        for digit in "70" { app.buttons[String(digit)].tap() }
    }

    @MainActor
    private func openLeverage(_ ticker: String, in app: XCUIApplication) throws -> XCUIElement {
        openTicket(ticker, in: app)
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.chip.5X"].waitForExistence(timeout: 5))
        app.buttons["leverage.chip.5X"].tap()
        let ruler = app.descendants(matching: .any)["leverage.ruler"]
        ruler.waitUntilSettled()
        try reads("5X", ruler)
        return ruler
    }

    @MainActor
    private func review(_ ticker: String, chip: String, in app: XCUIApplication) throws -> XCUIElement {
        openTicket(ticker, in: app)
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.chip.\(chip)"].waitForExistence(timeout: 5))
        app.buttons["leverage.chip.\(chip)"].tap()
        app.buttons["leverage.done"].tap()
        app.buttons["ticket.review"].tap()
        let confirm = app.buttons["review.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.waitUntilSettled()
        return confirm
    }

    /// The ruler's own words, at rest: "14X. Liquidation price $54.61, 4.7% below. Caution."
    @MainActor
    private func reads(_ leverage: String, _ ruler: XCUIElement, and words: String...) throws {
        let value = try XCTUnwrap(ruler.value as? String)
        XCTAssertTrue(value.hasPrefix("\(leverage). "), value)
        for word in words { XCTAssertTrue(value.contains(word), value) }
    }

    private func rest(_ seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }

    /// Wall clock times in the log, to find the shot in the recording.
    private func mark(_ name: String) {
        print("FILM-MARK \(name) \(Date().timeIntervalSince1970)")
    }
}

/// A finger that knows where things are before the shot begins.
@MainActor
private struct Hand {
    /// One bar of the ruler, in the sheet's own points.
    private static let bar: CGFloat = 36
    /// What the finger travels before the ruler starts to follow it. To set on the trial run.
    private static let slack: CGFloat = 10

    private let origin: XCUICoordinate
    private let ruler: CGRect
    /// iOS 26 draws a partial sheet at about 0.96, and the ruler with it.
    private let scale: CGFloat

    init(app: XCUIApplication, on element: XCUIElement) {
        origin = app.coordinate(withNormalizedOffset: .zero)
        ruler = element.frame
        // The ruler is as wide as the screen less 16 pt on each side.
        scale = min(1, element.frame.width / (app.frame.width - 32))
    }

    func place(of element: XCUIElement) -> CGPoint { CGPoint(x: element.frame.midX, y: element.frame.midY) }

    func tap(_ point: CGPoint) { at(point).tap() }

    func hold(_ point: CGPoint, for seconds: TimeInterval) { at(point).press(forDuration: seconds) }

    /// Moves the ruler by whole bars and stops before letting go, so it never glides on. Up is a drag to the left.
    /// Low on the ruler, so the finger's place is never on a figure.
    func drag(steps: Int, speed: CGFloat) {
        let way: CGFloat = steps > 0 ? -1 : 1
        let distance = CGFloat(abs(steps)) * Self.bar * scale + Self.slack
        let from = CGPoint(x: ruler.midX - way * distance / 2, y: ruler.minY + ruler.height * 0.75)
        at(from).press(
            forDuration: 0.05, thenDragTo: at(CGPoint(x: from.x + way * distance, y: from.y)),
            withVelocity: XCUIGestureVelocity(rawValue: speed), thenHoldForDuration: 0.25)
    }

    private func at(_ point: CGPoint) -> XCUICoordinate {
        origin.withOffset(CGVector(dx: point.x, dy: point.y))
    }
}
