import Foundation
import XCTest

@testable import TradingCore

final class OrderFlowTests: XCTestCase {
    private let flow = OrderFlow()
    private let rules = TradingRules.demo

    private func preview(price: String = "187.01", kind: OrderKind = .market) throws -> OrderPreview {
        var sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        sol.price = .exact(price)
        let ticket = OrderTicket(market: sol, direction: .long, kind: kind, amount: 70, leverage: 5)
        return OrderPreview(ticket: ticket, amount: 70, rules: rules)
    }

    private func run(_ events: [OrderFlowEvent], from state: OrderFlowState = .editing) -> OrderFlowState {
        events.reduce(state) { flow.reduce($0, $1) }
    }

    func testMarketOrderOpens() throws {
        let order = try preview()
        let submitting = run([.review(order), .confirm])
        guard case .submitting(let sent, let limit) = submitting else {
            return XCTFail("Expected submitting, got \(submitting)")
        }
        XCTAssertEqual(sent, order)
        XCTAssertEqual(limit, .exact("187.94505"))
        XCTAssertEqual(run([.filled], from: submitting), .completed(.positionOpened(order)))
    }

    /// SOL long from $200.00 with a take profit at $202.00. The price goes to $204.00: neither a new price accepted nor
    /// a second try may send it, because it would open at $204.00 and close at once at $202.00, at a loss.
    func testAnAutoClosePriceTheMarketPassedStopsTheOrder() throws {
        func order(_ price: String, stopLoss: Decimal? = nil) throws -> OrderPreview {
            var sol = try XCTUnwrap(DemoData.market("SOL-USD"))
            sol.price = .exact(price)
            let ticket = OrderTicket(
                market: sol, direction: .long, amount: 70, leverage: 5,
                autoClose: stopLoss.map { AutoClose(stopLoss: $0) } ?? AutoClose(takeProfit: 202))
            return OrderPreview(ticket: ticket, amount: 70, rules: rules)
        }
        func issue(_ preview: OrderPreview, at price: Decimal) -> TicketIssue? {
            TicketValidator.reviewIssue(preview, marketPrice: price, available: 1_000, ticker: "SOL")
        }
        let first = try order("200.00")
        let later = try order("204.00")
        XCTAssertNil(issue(first, at: 200))
        XCTAssertEqual(issue(later, at: 204), .takeProfitWrongSide(referencePrice: 204))

        let accepted = run([.review(first), .priceUpdated(later), .acceptNewPrice])
        XCTAssertEqual(accepted, .reviewing(later))
        XCTAssertEqual(run([.confirm], from: accepted), accepted)
        for failure in [OrderFlowEvent.rejected, .notSent] {
            let failed = run([.review(first), .confirm, failure, .priceUpdated(later)])
            XCTAssertEqual(run([.retry], from: failed), failed)
        }
        // Back under the take profit it can be sent.
        guard case .submitting = run([.priceUpdated(first), .acceptNewPrice, .confirm], from: accepted) else {
            return XCTFail("It should be sent again")
        }

        // Under 0.50% no new figures are asked for, and the price of now still counts.
        let near = try order("201.50")
        XCTAssertEqual(issue(near, at: .exact("202.40")), .takeProfitWrongSide(referencePrice: .exact("202.40")))
        let stop = try order("200.00", stopLoss: .exact("199.50"))
        XCTAssertEqual(issue(stop, at: .exact("199.20")), .stopLossWrongSide(referencePrice: .exact("199.20")))
        let text = try TicketCopy.reviewMessage(XCTUnwrap(issue(later, at: 204)), later)
        XCTAssertEqual(text, "Set the take profit above the current price, $204.00. Edit Auto close.")
    }

    /// Away from its field each line names what to set. In the field, and on the chart, it stays "it".
    func testAnAutoCloseLineNamesItselfAwayFromItsField() {
        func lines(_ direction: Direction, isLimit: Bool = false) -> [String?] {
            let basis = AutoCloseBasis(
                direction: direction, referencePrice: .exact("57.20"), leverage: 5, liquidationPrice: .exact("45.89"),
                size: nil, isLimit: isLimit)
            let issues: [TicketIssue] = [
                .takeProfitWrongSide(referencePrice: .exact("57.20")),
                .stopLossWrongSide(referencePrice: .exact("57.20")),
                .stopLossBeyondLiquidation(liquidationPrice: .exact("45.89")),
            ]
            return issues.map { TicketCopy.autoCloseNotice($0, basis) }
        }
        XCTAssertEqual(
            lines(.long),
            [
                "Set the take profit above the current price, $57.20. Edit Auto close.",
                "Set the stop loss below the current price, $57.20. Edit Auto close.",
                "Set the stop loss above $45.89, where the position is liquidated. Edit Auto close.",
            ])
        XCTAssertEqual(
            lines(.short, isLimit: true),
            [
                "Set the take profit below the limit price, $57.20. Edit Auto close.",
                "Set the stop loss above the limit price, $57.20. Edit Auto close.",
                "Set the stop loss below $45.89, where the position is liquidated. Edit Auto close.",
            ])
    }

    /// The balance and the limit are asked in the same place.
    func testReviewAsksTheBalanceAndTheLimit() throws {
        let order = try preview()
        XCTAssertEqual(
            TicketValidator.reviewIssue(order, marketPrice: .exact("187.01"), available: 70, ticker: "SOL"),
            .aboveAvailableWithFee(available: 70, needed: .exact("70.18")))
        XCTAssertEqual(
            TicketValidator.reviewIssue(order, marketPrice: .exact("187.01"), available: 20, ticker: "SOL"),
            .aboveAvailable(available: 20))
        let limit = try preview(kind: .limit(price: 180))
        XCTAssertNil(TicketValidator.reviewIssue(limit, marketPrice: 185, available: 1_000, ticker: "SOL"))
        XCTAssertEqual(
            TicketValidator.reviewIssue(limit, marketPrice: 179, available: 1_000, ticker: "SOL"),
            .limitWrongSide(limitPrice: 180, direction: .long, ticker: "SOL"))
    }

    func testLimitOrderIsPlacedNotOpened() throws {
        let order = try preview(kind: .limit(price: 180))
        XCTAssertEqual(run([.review(order), .confirm, .filled]), .completed(.limitOrderPlaced(order)))
    }

    /// "Nothing was charged" only after a confirmed rejection or a request that never left.
    func testRejectedAndNotSentCanBeRetriedOrEdited() throws {
        let order = try preview()
        for failure in [OrderFlowEvent.rejected, .notSent] {
            let failed = run([.review(order), .confirm, failure])
            XCTAssertTrue(failed.nothingCharged)
            guard case .submitting = run([.retry], from: failed) else {
                return XCTFail("Retry should send the order again")
            }
            XCTAssertEqual(run([.edit], from: failed), .editing)
        }
    }

    /// No answer: it may have opened, so there is no Try again while positions are queried.
    func testUnknownOutcomeWaitsForTheLookup() throws {
        let order = try preview()
        let unknown = run([.review(order), .confirm, .timedOut])
        XCTAssertEqual(unknown, .unknown(order))
        XCTAssertFalse(unknown.nothingCharged)
        XCTAssertEqual(run([.retry, .edit], from: unknown), unknown)
        XCTAssertEqual(run([.found], from: unknown), .completed(.openedAfterDelay(order)))
        XCTAssertEqual(run([.absent], from: unknown), .rejected(order))
        XCTAssertEqual(run([.lookupExpired], from: unknown), .stillChecking(order))
        XCTAssertEqual(run([.lookupExpired, .found], from: unknown), .completed(.openedAfterDelay(order)))
    }

    /// SOL moves from $187.01 to $188.00 (0.53%) during review: the liquidation price becomes $151.34.
    func testPriceMovedMustBeAcceptedBeforeConfirming() throws {
        let reviewed = try preview()
        let moved = try preview(price: "188.00")
        XCTAssertEqual(NumberFormat.liquidationPrice(moved.liquidationPrice, direction: .long), "$151.34")

        let state = run([.review(reviewed), .priceUpdated(moved)])
        XCTAssertEqual(state, .priceMoved(reviewed: reviewed, current: moved))
        XCTAssertEqual(run([.confirm], from: state), state, "Confirm is ignored until the new price is accepted")
        XCTAssertEqual(run([.acceptNewPrice], from: state), .reviewing(moved))
        XCTAssertEqual(run([.edit], from: state), .editing)
    }

    /// The notice fires from 0.50% inclusive (shared rule, 20 December 2026; was 0.10%).
    func testPriceMovedThreshold() throws {
        let reviewed = try preview()
        XCTAssertEqual(run([.review(reviewed), .priceUpdated(try preview(price: "187.34"))]), .reviewing(reviewed))
        XCTAssertEqual(run([.review(reviewed), .priceUpdated(try preview(price: "187.94"))]), .reviewing(reviewed))
        let exactly = try preview(price: "187.94505")
        XCTAssertEqual(
            run([.review(reviewed), .priceUpdated(exactly)]), .priceMoved(reviewed: reviewed, current: exactly)
        )
    }

    func testPriceComingBackClearsTheNotice() throws {
        let reviewed = try preview()
        let moved = try preview(price: "188.00")
        XCTAssertEqual(run([.review(reviewed), .priceUpdated(moved), .priceUpdated(reviewed)]), .reviewing(reviewed))
    }

    func testLimitOrdersIgnorePriceUpdates() throws {
        let reviewed = try preview(kind: .limit(price: 180))
        let other = try preview(price: "150.00", kind: .limit(price: 180))
        XCTAssertEqual(run([.review(reviewed), .priceUpdated(other)]), .reviewing(reviewed))
    }

    func testEventsThatDoNotApplyAreIgnored() throws {
        let order = try preview()
        XCTAssertEqual(run([.confirm]), .editing)
        XCTAssertEqual(run([.filled]), .editing)
        XCTAssertEqual(run([.review(order), .retry]), .reviewing(order))
        let done = run([.review(order), .confirm, .filled])
        XCTAssertEqual(run([.confirm, .edit, .retry], from: done), done)
        guard case .submitting = run([.review(order), .confirm, .edit]) else {
            return XCTFail("Edit is ignored while submitting")
        }
    }
}
