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
