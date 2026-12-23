import XCTest

@testable import TradingCore

/// What the answer to an order does: the price it opens at, a limit already passed, and limits against their fee.
final class OrderAnswerTests: XCTestCase {
    private let rules = DemoData.rules

    private func market(_ price: String) throws -> Market {
        var sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        sol.price = .exact(price)
        return sol
    }

    private func ticket(
        _ price: String = "187.01",
        _ direction: Direction = .long,
        kind: OrderKind = .market,
        autoClose: AutoClose = .none
    ) throws -> OrderTicket {
        OrderTicket(
            market: try market(price), direction: direction, kind: kind, amount: 70, leverage: 5, autoClose: autoClose)
    }

    private func preview(_ ticket: OrderTicket) -> OrderPreview {
        OrderPreview(ticket: ticket, amount: 70, rules: rules)
    }

    func testAMarketOrderOpensAtThePriceOfTheAnswer() throws {
        let sent = preview(try ticket())
        let limit = TradingMath.slippageLimit(
            direction: .long, acceptedPrice: sent.entryPrice, tolerance: .exact("0.005"))
        let opened = try XCTUnwrap(sent.filled(at: .exact("187.50"), limitPrice: limit, rules: rules))
        XCTAssertEqual(opened.entryPrice, .exact("187.50"))
        XCTAssertEqual(opened.margin, sent.margin)
        XCTAssertEqual(opened.size, sent.size)
        XCTAssertGreaterThan(opened.liquidationPrice, sent.liquidationPrice)
        // Better is taken too; past the limit, it does not open.
        XCTAssertEqual(sent.filled(at: 180, limitPrice: limit, rules: rules)?.entryPrice, 180)
        XCTAssertNil(sent.filled(at: .exact("188.20"), limitPrice: limit, rules: rules))
    }

    func testItDoesNotOpenPastItsTakeProfit() throws {
        let sent = preview(try ticket(autoClose: AutoClose(takeProfit: .exact("187.50"))))
        XCTAssertNil(sent.filled(at: .exact("187.60"), limitPrice: .exact("187.94"), rules: rules))
    }

    func testALimitRestsAtItsOwnPrice() throws {
        let sent = preview(try ticket(kind: .limit(price: 180)))
        XCTAssertEqual(sent.filled(at: 200, limitPrice: 1, rules: rules), sent)
    }

    func testTheFlowCompletesWithTheOpenedFigures() throws {
        let sent = preview(try ticket())
        let opened = preview(try ticket("187.50"))
        let flow = OrderFlow()
        let state = [OrderFlowEvent.review(sent), .confirm, .filledAt(opened)].reduce(.editing, flow.reduce)
        XCTAssertEqual(state, .completed(.positionOpened(opened)))
    }

    func testTryAgainSendsThePriceOfNow() throws {
        let sent = preview(try ticket())
        let now = preview(try ticket("190"))
        let flow = OrderFlow()
        let state = [OrderFlowEvent.review(sent), .confirm, .rejected, .priceUpdated(now), .retry]
            .reduce(.editing, flow.reduce)
        guard case .submitting(let again, _) = state else { return XCTFail("\(state)") }
        XCTAssertEqual(again.entryPrice, 190)
    }

    func testALimitTheMarketHasPassedIsRefused() throws {
        for (direction, price) in [(Direction.long, Decimal(200)), (.short, 180)] {
            let state = TicketValidator.evaluate(
                try ticket("187.01", direction, kind: .limit(price: price)), available: 1_950, rules: rules)
            XCTAssertEqual(state.issues, [.limitWrongSide(limitPrice: price, asset: "SOL", direction: direction)])
        }
        // At the price on screen it is allowed.
        let same = TicketValidator.evaluate(
            try ticket("187.014", kind: .limit(price: .exact("187.01"))), available: 1_950, rules: rules)
        XCTAssertEqual(same.issues, [])
    }

    func testWhereALimitStarts() {
        XCTAssertEqual(LimitPrice.starting(direction: .long, market: .exact("187.01")), .exact("186.07"))
        XCTAssertEqual(LimitPrice.starting(direction: .short, market: .exact("187.01")), .exact("187.95"))
        let text = LimitPrice.passedText(asset: "SOL", direction: .long, limit: 240)
        XCTAssertEqual(text, "SOL is already below $240.00. Set a lower price or use Market.")
    }

    /// Each limit is settled against its own fee, and available never goes below zero.
    func testALimitWhoseFeeDoesNotFitIsCancelled() throws {
        let order = preview(try ticket(kind: .limit(price: 180)))
        var account = DemoAccount(available: .exact("70.02"), positions: [], history: [])
        account.place(order)
        XCTAssertEqual(account.available, .exact("0.02"))
        let events = account.process(marks: ["SOL-USD": 179])
        XCTAssertEqual(
            events.limits.map(\.text),
            ["SOL limit long cancelled. Not enough available for its $0.18 fee. $70.00 back to available."])
        XCTAssertEqual(account.available, .exact("70.02"))
        XCTAssertTrue(account.positions.isEmpty)
        XCTAssertTrue(account.orders.isEmpty)
    }

    func testAFilledLimitIsTold() throws {
        var account = DemoAccount(available: 100, positions: [], history: [])
        account.place(preview(try ticket(kind: .limit(price: 180))))
        let events = account.process(marks: ["SOL-USD": 179])
        XCTAssertEqual(events.limits.map(\.text), ["SOL limit long filled at $180.00."])
        XCTAssertEqual(events.limits.first?.positionID, account.positions.first?.id)
    }

    /// No two chips set the same leverage.
    func testChipsLeaveOutTheStepsOfTheMaximum() {
        XCTAssertEqual(LeverageReading.chips(maximum: 25).map(\.title), ["Min", "2X", "5X", "10X", "Max"])
        XCTAssertEqual(LeverageReading.chips(maximum: 10).map(\.title), ["Min", "2X", "5X", "Max"])
        XCTAssertEqual(LeverageReading.chips(maximum: 5).map(\.title), ["Min", "2X", "Max"])
    }
}
