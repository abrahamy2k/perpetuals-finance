import XCTest

@testable import TradingCore

/// The one way to send an order in Danger. No path may send one that was not held or confirmed.
final class HoldToSendTests: XCTestCase {
    private func preview(_ leverage: Int = 80, price: String = "118142.72", limit: Bool = false) -> OrderPreview {
        let market = Market(
            symbol: "BTC-USD", baseAsset: "BTC", name: "Bitcoin", price: .exact(price), change24h: 0, maxLeverage: 80)
        let kind: OrderKind = limit ? .limit(price: .exact(price)) : .market
        return OrderPreview(
            ticket: OrderTicket(market: market, direction: .long, kind: kind, leverage: leverage), amount: 70,
            rules: .demo)
    }

    private typealias Step = (event: HoldToSend.Event, at: Int)

    /// Plays events on one order and returns when it was sent.
    private func sent(_ steps: [Step], _ order: OrderPreview? = nil) -> [Int] {
        var button = HoldToSend()
        let order = order ?? preview()
        return steps.compactMap { button.handle($0.event, order: order, at: $0.at)?.order == order ? $0.at : nil }
    }

    func testAHoldThatFillsIsSentOnce() {
        XCTAssertEqual(sent([(.pressed, 0), (.tick, 400), (.tick, 700), (.tick, 800), (.released, 900)]), [700])
        XCTAssertEqual(sent([(.pressed, 0), (.tick, 699)]), [])
    }

    func testLettingGoSendsNothingAndSaysWhy() {
        var button = HoldToSend()
        let order = preview()
        XCTAssertNil(button.handle(.pressed, order: order, at: 0))
        XCTAssertNil(button.handle(.released, order: order, at: 620))
        XCTAssertEqual(button.phase, .short(since: 620))
        // The timer of the hold arrives late: there is nothing to send.
        XCTAssertNil(button.handle(.tick, order: order, at: 700))
        XCTAssertNil(button.handle(.tick, order: order, at: 2_219))
        XCTAssertEqual(button.phase, .short(since: 620))
        XCTAssertNil(button.handle(.tick, order: order, at: 2_220))
        XCTAssertEqual(button.phase, .rest)
    }

    func testAFingerThatDriftsOrIsTakenSendsNothing() {
        XCTAssertEqual(sent([(.pressed, 0), (.lost, 100), (.tick, 700), (.released, 900)]), [])
    }

    /// A tap asks. The answer is heard once the pause has passed.
    func testATapAsksAndASecondPressAnswers() {
        var button = HoldToSend()
        let order = preview()
        _ = button.handle(.pressed, order: order, at: 0)
        XCTAssertNil(button.handle(.released, order: order, at: 299))
        XCTAssertEqual(button.phase, .asking(order, since: 299))
        XCTAssertNil(button.handle(.pressed, order: order, at: 999))
        XCTAssertEqual(button.handle(.released, order: order, at: 1_050)?.order, order)
        XCTAssertEqual(button.phase, .rest)
    }

    func testQuickTapsSendNothing() {
        let taps: [Step] = [
            (.pressed, 0), (.released, 60), (.pressed, 200), (.released, 260), (.pressed, 400), (.released, 460),
        ]
        XCTAssertEqual(sent(taps), [])
        // Pressed before it listens and let go after: it did not answer the question it saw.
        XCTAssertEqual(sent([(.pressed, 0), (.released, 60), (.pressed, 700), (.released, 900)]), [])
        // A question is not a hold: keeping the finger on it sends nothing by itself.
        XCTAssertEqual(sent([(.pressed, 0), (.released, 60), (.pressed, 900), (.tick, 1_700), (.lost, 1_800)]), [])
    }

    func testKeysAndAssistiveTechTakeTheSameTwoSteps() {
        XCTAssertEqual(sent([(.activated, 0), (.activated, 30), (.activated, 699)]), [])
        XCTAssertEqual(sent([(.activated, 0), (.activated, 700)]), [700])
        XCTAssertEqual(sent([(.activated, 0), (.dismissed, 400), (.activated, 1_200)]), [])
    }

    /// Prices went stale, the figures changed or the order left Danger, in the middle of a hold or a question.
    func testAnyChangeOfTheOrderCancels() {
        let order = preview()
        let others: [OrderPreview?] = [nil, preview(price: "118742.72"), preview(20), preview(limit: true)]
        for other in others {
            for start in [[HoldToSend.Event.pressed], [.pressed, .released]] {
                for event in [HoldToSend.Event.changed, .tick, .released, .activated] {
                    var button = HoldToSend()
                    for (index, step) in start.enumerated() { _ = button.handle(step, order: order, at: index * 50) }
                    XCTAssertNil(button.handle(event, order: other, at: 5_000))
                    XCTAssertEqual(button.phase, .rest)
                    // And it does not come back with the first order.
                    XCTAssertNil(button.handle(.tick, order: order, at: 5_010))
                    XCTAssertNil(button.handle(.released, order: order, at: 5_020))
                }
            }
        }
    }

    /// Whatever the order of events, what is sent was held for 700 ms or asked about at least 700 ms before.
    func testNoSequenceSendsAnOrderThatWasNotHeldOrConfirmed() {
        let events: [HoldToSend.Event] = [.pressed, .released, .lost, .activated, .dismissed, .tick, .changed]
        let order = preview()
        var generator = SeededGenerator(seed: 11)
        var count = 0
        for _ in 0..<4_000 {
            var button = HoldToSend()
            var time = 0
            for _ in 0..<14 {
                time += Int(generator.next() % 500)
                let event = events[Int(generator.next() % UInt64(events.count))]
                let isSendable = generator.next() % 12 != 0
                let before = button.phase
                guard let held = button.handle(event, order: isSendable ? order : nil, at: time) else { continue }
                count += 1
                XCTAssertTrue(isSendable)
                XCTAssertEqual(held.order, order)
                switch before {
                case .holding(_, let since): XCTAssertTrue(event == .tick && time - since >= 700)
                case .asking(_, let since): XCTAssertTrue(time - since >= 700 && event != .tick)
                case .rest, .short: XCTFail("Sent from \(before) on \(event)")
                }
            }
        }
        XCTAssertGreaterThan(count, 50)
    }

    // MARK: The order's path

    /// A tap cannot send in Danger, not the first time and not again after it was not placed. A held order can.
    func testTheFlowSendsNothingInDangerWithoutAHold() throws {
        let flow = OrderFlow()
        let order = preview()
        XCTAssertEqual(order.assessment.state, .danger)
        for state in [OrderFlowState.reviewing(order), .rejected(order), .notSent(order)] {
            XCTAssertEqual(flow.reduce(state, .confirm), state)
            XCTAssertEqual(flow.reduce(state, .retry), state)
            var button = HoldToSend()
            _ = button.handle(.pressed, order: order, at: 0)
            let held = try XCTUnwrap(button.handle(.tick, order: order, at: 700))
            guard case .submitting(let submitted, _) = flow.reduce(state, .held(held)) else {
                return XCTFail("A held order is sent")
            }
            XCTAssertEqual(submitted, order)
            // Held on other figures: not this order.
            let other = preview(price: "119000.00")
            XCTAssertEqual(flow.reduce(.reviewing(other), .held(held)), .reviewing(other))
            XCTAssertEqual(
                flow.reduce(.priceMoved(reviewed: order, current: other), .held(held)),
                .priceMoved(reviewed: order, current: other))
        }
    }

    /// After it was not placed the price goes on: a second try is sent on the figures of now, and a hold that began on
    /// the old ones is not. The figures follow every price, also under 0.50%.
    func testASecondTryFollowsThePrice() throws {
        let flow = OrderFlow()
        let order = preview()
        let near = preview(price: "118200.00")
        let moved = preview(price: "120000.00")
        var button = HoldToSend()
        _ = button.handle(.pressed, order: order, at: 0)
        let held = try XCTUnwrap(button.handle(.tick, order: order, at: 700))
        for state in [OrderFlowState.rejected(order), .notSent(order)] {
            let shown: OrderFlowState = state == .rejected(order) ? .rejected(near) : .notSent(near)
            XCTAssertEqual(flow.reduce(state, .priceUpdated(near)), shown)
            let now = flow.reduce(state, .priceUpdated(moved))
            XCTAssertTrue(now.nothingCharged)
            XCTAssertEqual(flow.reduce(now, .held(held)), now, "Held on the old figures")
            _ = button.handle(.pressed, order: moved, at: 1_000)
            let again = try XCTUnwrap(button.handle(.tick, order: moved, at: 1_700))
            guard case .submitting(let submitted, _) = flow.reduce(now, .held(again)) else {
                return XCTFail("A held order is sent")
            }
            XCTAssertEqual(submitted, moved)
        }
        let safe = flow.reduce(.rejected(preview(5)), .priceUpdated(preview(5, price: "120000.00")))
        guard case .submitting(let submitted, _) = flow.reduce(safe, .retry) else { return XCTFail("Not sent") }
        XCTAssertEqual(submitted.entryPrice, .exact("120000.00"))
        // In Danger by now, with a limit too: a tap no longer sends it.
        let risky = flow.reduce(.rejected(preview(5, limit: true)), .priceUpdated(preview(limit: true)))
        XCTAssertEqual(flow.reduce(risky, .retry), .rejected(preview(limit: true)))
    }

    func testATapStillSendsOutsideDanger() {
        let order = preview(5)
        guard case .submitting = OrderFlow().reduce(.reviewing(order), .confirm) else { return XCTFail("Not sent") }
        var button = HoldToSend()
        _ = button.handle(.pressed, order: order, at: 0)
        XCTAssertNil(button.handle(.tick, order: order, at: 900), "The hold is for Danger only")
    }

    func testWhatTheButtonSays() {
        let order = preview()
        XCTAssertEqual(TicketCopy.holdButton(order, again: false), "Hold to open long \u{00B7} $70")
        XCTAssertEqual(TicketCopy.holdButton(order, again: true), "Hold to try again")
        XCTAssertEqual(TicketCopy.confirmButton(order), "Confirm: open long \u{00B7} $70")
        XCTAssertEqual(TicketCopy.confirmButton(preview(limit: true)), "Confirm: place limit long \u{00B7} $70")
    }
}
