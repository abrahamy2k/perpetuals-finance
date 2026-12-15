import Foundation
import XCTest

@testable import TradingCore

final class TicketValidatorTests: XCTestCase {
    private let rules = TradingRules.demo
    private let available = Decimal.exact("1950.14")

    private func solTicket(
        _ direction: Direction = .long,
        margin: Decimal? = 70,
        leverage: Int = 5,
        kind: OrderKind = .market,
        autoClose: AutoClose = .none
    ) throws -> OrderTicket {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        return OrderTicket(
            market: sol, direction: direction, kind: kind, margin: margin, leverage: leverage, autoClose: autoClose
        )
    }

    private func evaluate(_ ticket: OrderTicket) -> TicketState {
        TicketValidator.evaluate(ticket, available: available, rules: rules)
    }

    func testEmpty() throws {
        XCTAssertEqual(evaluate(try solTicket(margin: nil)), .empty)
        XCTAssertEqual(evaluate(try solTicket(margin: 0)), .empty)
    }

    func testValidLong() throws {
        let state = evaluate(try solTicket())
        guard case .valid(let preview) = state else { return XCTFail("Expected a valid ticket, got \(state)") }
        XCTAssertEqual(preview.size, 350)
        XCTAssertEqual(preview.quantity.rounded(scale: 4), .exact("1.8716"))
        XCTAssertEqual(preview.entryPrice, .exact("187.01"))
        XCTAssertEqual(preview.liquidationPrice.cents, .exact("150.54"))
        XCTAssertEqual(NumberFormat.distancePercent(preview.distanceToLiquidation), "19.5%")
        XCTAssertEqual(preview.fee.cents, .exact("0.18"))
        XCTAssertEqual(preview.order.margin, 70)
    }

    func testValidShort() throws {
        let state = evaluate(try solTicket(.short))
        XCTAssertEqual(state.preview?.liquidationPrice.cents, .exact("223.48"))
        XCTAssertTrue(state.issues.isEmpty)
    }

    func testAboveAvailable() throws {
        let state = evaluate(try solTicket(margin: 2000))
        XCTAssertEqual(state.issues, [.aboveAvailable(available: available)])
        XCTAssertEqual(state.preview?.size, 10_000)
        XCTAssertEqual(evaluate(try solTicket(margin: available)).issues, [])
    }

    func testBelowMinimum() throws {
        XCTAssertEqual(evaluate(try solTicket(margin: 1, leverage: 5)).issues, [.belowMinimum(minimumPositionSize: 10)])
        XCTAssertEqual(evaluate(try solTicket(margin: 2, leverage: 5)).issues, [])
    }

    func testLeverageRange() throws {
        XCTAssertEqual(evaluate(try solTicket(leverage: 26)).issues, [.leverageOutOfRange(maximum: 25)])
        XCTAssertEqual(evaluate(try solTicket(leverage: 0)).issues, [.leverageOutOfRange(maximum: 25)])
        XCTAssertEqual(evaluate(try solTicket(leverage: 25)).issues, [])
        XCTAssertEqual(evaluate(try solTicket(leverage: 1)).issues, [])
    }

    func testLimitOrderUsesItsOwnPrice() throws {
        let state = evaluate(try solTicket(kind: .limit(price: 180)))
        XCTAssertEqual(state.preview?.entryPrice, 180)
        XCTAssertEqual(state.preview?.liquidationPrice.cents, .exact("144.90"))
        XCTAssertEqual(evaluate(try solTicket(kind: .limit(price: 0))).issues, [.limitPriceMissing])
    }

    func testAutoCloseResultsInDollars() throws {
        let autoClose = AutoClose(takeProfit: .exact("205.71"), stopLoss: .exact("177.66"))
        let state = evaluate(try solTicket(autoClose: autoClose))
        XCTAssertTrue(state.issues.isEmpty)
        XCTAssertEqual(state.preview?.takeProfitResult?.rounded(scale: 0), 35)
        XCTAssertEqual(state.preview?.stopLossResult?.rounded(scale: 1), .exact("-17.5"))
    }

    func testStopLossBeyondLiquidationIsBlocked() throws {
        let state = evaluate(try solTicket(autoClose: AutoClose(stopLoss: 150)))
        guard case .stopLossBeyondLiquidation(let liquidation)? = state.issues.first else {
            return XCTFail("Expected the stop loss to be blocked, got \(state.issues)")
        }
        XCTAssertEqual(liquidation.cents, .exact("150.54"))
        XCTAssertEqual(state.issues.count, 1)
    }

    func testAutoCloseOnTheWrongSideForALong() throws {
        let entry = Decimal.exact("187.01")
        let state = evaluate(try solTicket(autoClose: AutoClose(takeProfit: 180, stopLoss: 190)))
        XCTAssertEqual(state.issues, [.takeProfitWrongSide(entryPrice: entry), .stopLossWrongSide(entryPrice: entry)])
    }

    func testAutoCloseForAShortIsMirrored() throws {
        let valid = evaluate(try solTicket(.short, autoClose: AutoClose(takeProfit: 170, stopLoss: 200)))
        XCTAssertTrue(valid.issues.isEmpty)
        XCTAssertEqual(valid.preview?.takeProfitResult?.cents, .exact("31.84"))

        let beyond = evaluate(try solTicket(.short, autoClose: AutoClose(stopLoss: 225)))
        guard case .stopLossBeyondLiquidation? = beyond.issues.first else {
            return XCTFail("Expected the stop loss to be blocked, got \(beyond.issues)")
        }

        let entry = Decimal.exact("187.01")
        let wrong = evaluate(try solTicket(.short, autoClose: AutoClose(takeProfit: 190, stopLoss: 180)))
        XCTAssertEqual(wrong.issues, [.takeProfitWrongSide(entryPrice: entry), .stopLossWrongSide(entryPrice: entry)])
    }

    func testSeveralIssuesAreReportedTogether() throws {
        let state = evaluate(try solTicket(margin: 5000, autoClose: AutoClose(stopLoss: 100)))
        XCTAssertEqual(state.issues.count, 2)
        XCTAssertNotNil(state.preview)
    }

    /// The original design showed $15 at 5X as a $350 position. It is $75.
    func testPenguReviewFromTheOriginalDesign() throws {
        let pengu = try XCTUnwrap(DemoData.market("PENGU-USD"))
        let ticket = OrderTicket(market: pengu, direction: .long, margin: 15, leverage: 5)
        let state = TicketValidator.evaluate(ticket, available: available, rules: rules)
        XCTAssertEqual(state.preview?.size, 75)
    }
}
