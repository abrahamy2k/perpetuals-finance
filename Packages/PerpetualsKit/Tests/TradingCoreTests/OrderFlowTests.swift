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

    func testMarketOrderHappyPath() throws {
        let order = try preview()
        XCTAssertEqual(run([.review(order)]), .reviewing(order))
        XCTAssertEqual(run([.review(order), .confirm]), .submitting(order))
        XCTAssertEqual(
            run([.review(order), .confirm, .submissionSucceeded]),
            .completed(.positionOpened(order))
        )
    }

    func testLimitOrderIsPlacedNotOpened() throws {
        let order = try preview(kind: .limit(price: 180))
        XCTAssertEqual(
            run([.review(order), .confirm, .submissionSucceeded]),
            .completed(.limitOrderPlaced(order))
        )
    }

    func testFailureCanBeRetriedOrEdited() throws {
        let order = try preview()
        let failed = run([.review(order), .confirm, .submissionFailed])
        XCTAssertEqual(failed, .failed(order))
        XCTAssertEqual(run([.retry], from: failed), .submitting(order))
        XCTAssertEqual(run([.edit], from: failed), .editing)
    }

    /// SOL moves from $187.01 to $187.34 during review: the liquidation price becomes $150.81.
    func testPriceMovedMustBeAcceptedBeforeConfirming() throws {
        let reviewed = try preview()
        let moved = try preview(price: "187.34")
        XCTAssertEqual(NumberFormat.liquidationPrice(moved.liquidationPrice, direction: .long), "$150.81")

        let state = run([.review(reviewed), .priceUpdated(moved)])
        XCTAssertEqual(state, .priceMoved(reviewed: reviewed, current: moved))
        XCTAssertEqual(run([.confirm], from: state), state, "Confirm is ignored until the new price is accepted")
        XCTAssertEqual(run([.acceptNewPrice], from: state), .reviewing(moved))
        XCTAssertEqual(run([.acceptNewPrice, .confirm], from: state), .submitting(moved))
        XCTAssertEqual(run([.edit], from: state), .editing)
    }

    func testSmallMovesStayWithinTolerance() throws {
        let reviewed = try preview()
        let nudged = try preview(price: "187.10")
        XCTAssertEqual(run([.review(reviewed), .priceUpdated(nudged)]), .reviewing(reviewed))

        let strict = OrderFlow(priceTolerance: 0)
        XCTAssertEqual(
            strict.reduce(.reviewing(reviewed), .priceUpdated(nudged)),
            .priceMoved(reviewed: reviewed, current: nudged)
        )
    }

    func testPriceComingBackClearsTheWarning() throws {
        let reviewed = try preview()
        let moved = try preview(price: "187.34")
        let state = run([.review(reviewed), .priceUpdated(moved), .priceUpdated(reviewed)])
        XCTAssertEqual(state, .reviewing(reviewed))
    }

    func testLimitOrdersIgnorePriceUpdates() throws {
        let reviewed = try preview(kind: .limit(price: 180))
        let other = try preview(price: "150.00", kind: .limit(price: 170))
        XCTAssertEqual(run([.review(reviewed), .priceUpdated(other)]), .reviewing(reviewed))
    }

    func testEventsThatDoNotApplyAreIgnored() throws {
        let order = try preview()
        XCTAssertEqual(run([.confirm]), .editing)
        XCTAssertEqual(run([.submissionSucceeded]), .editing)
        XCTAssertEqual(run([.review(order), .retry]), .reviewing(order))
        XCTAssertEqual(run([.review(order), .confirm, .edit]), .submitting(order))
        let done = run([.review(order), .confirm, .submissionSucceeded])
        XCTAssertEqual(run([.confirm, .edit, .retry], from: done), done)
    }
}
