import XCTest

@testable import TradingCore

/// What a press on Review may send, and the price an order opens at.
final class OrderReviewTests: XCTestCase {
    private func order(
        _ price: String, _ direction: Direction = .long, leverage: Int = 5, autoClose: AutoClose = .none
    ) -> OrderPreview {
        let market = Market(
            symbol: "SOL-USD", baseAsset: "SOL", name: "Solana", price: .exact(price), change24h: 0, maxLeverage: 80)
        let ticket = OrderTicket(market: market, direction: direction, leverage: leverage, autoClose: autoClose)
        return OrderPreview(ticket: ticket, amount: 70, rules: .demo)
    }

    private func answer(
        _ review: inout OrderReview, _ answer: OrderReview.Answer = .filled, at price: String
    ) {
        review.answered(answer, marketPrice: .exact(price), available: 1_000, ticker: "SOL", rules: .demo)
    }

    private func sent(_ review: OrderReview) -> OrderPreview? {
        if case .submitting(let order, _) = review.state { return order }
        return nil
    }

    private func opened(_ review: OrderReview) -> OrderPreview? {
        if case .completed(.positionOpened(let order)) = review.state { return order }
        return nil
    }

    /// Review after an answer that placed nothing.
    private func notPlaced(_ first: OrderPreview) -> OrderReview {
        var review = OrderReview(first)
        var button = HoldToSend()
        _ = button.handle(.pressed, order: first, at: 0)
        if let held = button.handle(.tick, order: first, at: 700) { review.send(held) } else { review.act() }
        answer(&review, .rejected, at: "200.00")
        return review
    }

    // MARK: The price of an opening

    /// It opens at the price of the answer. Exactly 0.5% against still opens; past it, nothing is placed.
    func testItOpensAtThePriceOfTheAnswer() throws {
        let opening: [(Direction, String)] = [
            (.long, "201.00"), (.long, "196.00"), (.short, "199.00"), (.short, "204.00"),
        ]
        let refused: [(Direction, String)] = [(.long, "201.01"), (.short, "198.99")]
        for (index, (direction, price)) in (opening + refused).enumerated() {
            let reviewed = order("200.00", direction)
            var review = OrderReview(reviewed)
            review.act()
            answer(&review, at: price)
            guard index < opening.count else {
                XCTAssertEqual(review.state, .rejected(reviewed), "\(direction) \(price)")
                XCTAssertEqual(review.refusal, .moved, "\(direction) \(price)")
                continue
            }
            let position = try XCTUnwrap(opened(review), "\(direction) \(price)")
            XCTAssertEqual(position, order(price, direction), "\(direction) \(price)")
            XCTAssertEqual(position.margin, 70)
            XCTAssertEqual(position.size, 350)
        }
    }

    /// A better price that has passed the take profit would close at once: it is not placed.
    func testABetterPricePastAnAutoCloseIsNotPlaced() {
        var review = OrderReview(order("200.00", autoClose: AutoClose(stopLoss: 198)))
        review.act()
        answer(&review, at: "197.00")
        XCTAssertEqual(review.refusal, .issue(.stopLossWrongSide(referencePrice: 197)))
        XCTAssertNil(opened(review))
    }

    /// With no answer it is on its way as it was sent, and opens at the price of when it was sent.
    func testALateAnswerKeepsThePriceItWasSentAt() {
        let reviewed = order("200.00")
        var review = OrderReview(reviewed)
        review.act()
        answer(&review, .none, at: "210.00")
        XCTAssertEqual(review.state, .unknown(reviewed))
        review.priceUpdated(order("210.00"))
        review.resolved(.filled)
        XCTAssertEqual(review.state, .completed(.openedAfterDelay(reviewed)))
    }

    /// From its answer the position is watched and its money is spent, whatever screen is open.
    func testAnAnsweredOrderIsInTheAccountAtOnce() throws {
        var review = OrderReview(order("200.00", autoClose: AutoClose(stopLoss: 198)))
        review.act()
        answer(&review, at: "200.00")
        guard case .completed(let outcome) = review.state else { return XCTFail("\(review.state)") }
        var account = DemoAccount(available: 100, positions: [], history: [])
        let id = account.take(outcome)
        XCTAssertEqual(account.available, .exact("29.82"))
        // The price passes the stop and comes back while its result is still on screen.
        XCTAssertEqual(account.process(marks: ["SOL-USD": .exact("197.50")]).triggered, [id])
        account.process(marks: ["SOL-USD": 201])
        XCTAssertEqual(account.closed[id]?.kind, .stopLoss)
        XCTAssertTrue(account.positions.isEmpty)
    }

    /// Two orders with the same figures, both found after a delay: each result leads to its own position.
    func testTwinOrdersFoundLateKeepTheirOwnPosition() {
        let sent = order("200.00")
        var account = DemoAccount(available: 1_000, positions: [], history: [])
        let found = (0..<2).map { _ in
            let write = account.beginPending(.open(sent))
            return account.resolvePending(write.id, outcome: .filled, rules: { _ in .demo })?.resultID
        }
        XCTAssertNotEqual(found[0], found[1])
        XCTAssertEqual(found.map { account.take(.openedAfterDelay(sent), found: $0) }, found.compactMap { $0 })
        XCTAssertEqual(account.positions.count, 2)
    }

    /// A sheet that went while sending ends by the same rules, and a request that never left met no price.
    func testAnOrderWithNoSheetFollowsTheSameRules() throws {
        let sent = order("200.00")
        func decide(_ price: String) -> Result<OrderPreview, OrderReview.Refusal> {
            OrderReview.decide(
                sent, marketPrice: .exact(price), available: 1_000, ticker: "SOL", rules: .demo)
        }
        XCTAssertEqual(decide("201.01"), .failure(.moved))
        XCTAssertEqual(decide("199.00"), .success(order("199.00")))
        var account = DemoAccount(available: 1_000, positions: [], history: [])
        let write = account.beginPending(.open(sent))
        account.resolvePending(write.id, outcome: .filled, opened: order("199.00"), rules: { _ in .demo })
        XCTAssertEqual(account.positions.first?.entryPrice, 199)

        var review = OrderReview(sent)
        review.act()
        answer(&review, .notSent, at: "230.00")
        XCTAssertEqual(review.state, .notSent(sent))
        XCTAssertNil(review.refusal)
    }

    // MARK: A press

    /// The price crosses 0.50% under the finger on Try again: nothing is sent, and the figures follow it afterwards.
    func testTryAgainSendsNothingWhenThePriceLeaves() {
        var review = notPlaced(order("200.00"))
        review.pressBegan()
        review.priceUpdated(order("201.00"))
        XCTAssertEqual(review.state, .rejected(order("200.00")), "They stand still under the finger")
        review.act()
        XCTAssertNil(sent(review))
        review.pressEnded()
        XCTAssertEqual(review.state, .rejected(order("201.00")))
        review.act()
        XCTAssertEqual(sent(review), order("201.00"))
    }

    /// After Not placed the figures follow every price, and a press sends those it landed on.
    func testTryAgainSendsTheFiguresItLandedOn() {
        var review = notPlaced(order("200.00"))
        review.priceUpdated(order("200.40"))
        XCTAssertEqual(review.state, .rejected(order("200.40")))
        review.pressBegan()
        for price in ["200.60", "200.90", "201.20"] { review.priceUpdated(order(price)) }
        review.act()
        XCTAssertEqual(sent(review), order("200.40"))
    }

    /// The lift can be reported before the action or after it: both send the figures the finger landed on, and neither
    /// sends when the price had left.
    func testTheOrderOfLiftAndActionDoesNotMatter() {
        for liftsFirst in [true, false] {
            for (price, sends) in [("200.60", true), ("201.00", false)] {
                var review = notPlaced(order("200.00"))
                review.pressBegan()
                review.priceUpdated(order(price))
                if liftsFirst { review.pressEnded() }
                review.act()
                if !liftsFirst { review.pressEnded() }
                XCTAssertEqual(sent(review), sends ? order("200.00") : nil, "\(liftsFirst) \(price)")
            }
        }
    }

    /// A press that was taken back leaves nothing behind for an action with no finger.
    func testAPressTakenBackIsForgotten() {
        var review = notPlaced(order("200.00"))
        review.pressBegan()
        review.pressEnded()
        review.pressForgotten()
        review.priceUpdated(order("204.00"))
        review.act()
        XCTAssertEqual(sent(review), order("204.00"))
    }

    /// The price comes back while the finger is on Accept new price: it neither accepts nor sends.
    func testAcceptNeverSends() {
        var review = OrderReview(order("200.00"))
        review.priceUpdated(order("201.00"))
        review.pressBegan()
        review.priceUpdated(order("200.20"))
        review.act()
        XCTAssertEqual(review.state, .priceMoved(reviewed: order("200.00"), current: order("201.00")))
        review.pressEnded()
        XCTAssertEqual(review.state, .reviewing(order("200.00")))

        // Accepting on the figures it landed on.
        review.priceUpdated(order("201.00"))
        review.pressBegan()
        review.priceUpdated(order("201.30"))
        review.act()
        review.pressEnded()
        XCTAssertEqual(review.state, .reviewing(order("201.00")))
    }

    /// Several moves under 0.50% while the question is on the button: it stays, and the answer sends those figures.
    func testAQuestionHoldsTheFigures() throws {
        var review = notPlaced(order("200.00", leverage: 80))
        var button = HoldToSend()
        _ = button.handle(.activated, order: order("200.00", leverage: 80), at: 0)
        review.pressBegan()
        for (index, price) in ["200.20", "199.60", "200.80"].enumerated() {
            review.priceUpdated(order(price, leverage: 80))
            XCTAssertTrue(review.canAct)
            guard case .rejected(let shown) = review.state else { return XCTFail("\(review.state)") }
            XCTAssertNil(button.handle(.changed, order: shown, at: 1_000 * (index + 1)))
        }
        let held = try XCTUnwrap(button.handle(.activated, order: order("200.00", leverage: 80), at: 60_000))
        review.send(held)
        XCTAssertEqual(sent(review), order("200.00", leverage: 80))
    }

    /// At 0.50% the question goes back, nothing is sent, and the figures follow the price again.
    func testAQuestionGoesBackWhenThePriceLeaves() {
        var review = notPlaced(order("200.00", leverage: 80))
        var button = HoldToSend()
        _ = button.handle(.activated, order: order("200.00", leverage: 80), at: 0)
        review.pressBegan()
        review.priceUpdated(order("201.00", leverage: 80))
        XCTAssertFalse(review.canAct)
        // The sheet gives the button no order then.
        XCTAssertNil(button.handle(.changed, order: nil, at: 1_000))
        XCTAssertEqual(button.phase, .rest)
        review.pressEnded()
        XCTAssertEqual(review.state, .rejected(order("201.00", leverage: 80)))
        XCTAssertTrue(review.canAct)
    }

    // MARK: The card

    /// Under 0.50% the figures of the order stay, and the card reads the order and not the market.
    func testTheCardReadsTheOrder() {
        let reviewed = order("187.01")
        var review = OrderReview(reviewed)
        review.priceUpdated(order("186.10"))
        XCTAssertEqual(review.state, .reviewing(reviewed))
        let reading = LeverageReading(reviewed, maximum: 20)
        XCTAssertEqual(reading.liquidationText, "Liquidation at $150.55")
        XCTAssertEqual(reading.distanceText, "19.5%")
        XCTAssertEqual(reading.state, .safe)
        XCTAssertEqual(reading.maximum, 20)
    }
}
