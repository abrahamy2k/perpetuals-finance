import Foundation
import XCTest

@testable import TradingCore

final class TicketValidatorTests: XCTestCase {
    private let rules = TradingRules.demo
    private let available = Decimal.exact("1950.14")
    private let mark = Decimal.exact("187.01")

    private func solTicket(
        _ direction: Direction = .long,
        amount: Decimal? = 70,
        mode: AmountMode = .margin,
        leverage: Int = 5,
        kind: OrderKind = .market,
        autoClose: AutoClose = .none
    ) throws -> OrderTicket {
        OrderTicket(
            market: try XCTUnwrap(DemoData.market("SOL-USD")),
            direction: direction,
            kind: kind,
            amount: amount,
            amountMode: mode,
            leverage: leverage,
            autoClose: autoClose
        )
    }

    private func evaluate(_ ticket: OrderTicket) -> TicketState {
        TicketValidator.evaluate(ticket, available: available, rules: rules)
    }

    func testEmpty() throws {
        XCTAssertEqual(evaluate(try solTicket(amount: nil)), .empty)
        XCTAssertEqual(evaluate(try solTicket(amount: 0)), .empty)
    }

    func testValidLong() throws {
        let state = evaluate(try solTicket())
        guard case .valid(let preview) = state else { return XCTFail("Expected a valid ticket, got \(state)") }
        XCTAssertEqual(preview.size, 350)
        XCTAssertEqual(NumberFormat.liquidationPrice(preview.liquidationPrice, direction: .long), "$150.55")
        XCTAssertEqual(NumberFormat.riskPercent(preview.distanceToLiquidation), "19.5%")
        XCTAssertEqual(NumberFormat.dollars(preview.fee), "$0.18")
        XCTAssertEqual(preview.assessment.state, .safe)
        XCTAssertFalse(preview.highLeverageNotice)
        XCTAssertEqual(preview.order.size, 350)
    }

    func testValidShort() throws {
        let state = evaluate(try solTicket(.short))
        let preview = try XCTUnwrap(state.preview)
        XCTAssertEqual(NumberFormat.liquidationPrice(preview.liquidationPrice, direction: .short), "$223.47")
        XCTAssertTrue(state.issues.isEmpty)
    }

    func testHighLeverageOpensInCaution() throws {
        let preview = try XCTUnwrap(evaluate(try solTicket(leverage: 25)).preview)
        XCTAssertEqual(NumberFormat.liquidationPrice(preview.liquidationPrice, direction: .long), "$180.47")
        XCTAssertEqual(preview.assessment.state, .caution)
        XCTAssertTrue(preview.highLeverageNotice)
    }

    func testAboveAvailableAndMinimumMargin() throws {
        XCTAssertEqual(evaluate(try solTicket(amount: 2000)).issues, [.aboveAvailable(available: available)])
        XCTAssertEqual(evaluate(try solTicket(amount: .exact("9.99"))).issues, [.belowMinimum(minimumMargin: 10)])
        XCTAssertEqual(evaluate(try solTicket(amount: 10)).issues, [])
    }

    /// In size mode the margin is derived, and the minimum still applies to it.
    func testSizeMode() throws {
        let fourteen = try XCTUnwrap(evaluate(try solTicket(amount: 350, mode: .size, leverage: 25)).preview)
        XCTAssertEqual(fourteen.margin, 14)
        XCTAssertEqual(fourteen.size, 350)
        let small = try solTicket(amount: 50, mode: .size, leverage: 5)
        XCTAssertEqual(evaluate(small).preview?.margin, 10)
        XCTAssertEqual(evaluate(small).issues, [])
    }

    func testLeverageRange() throws {
        XCTAssertEqual(evaluate(try solTicket(leverage: 26)).issues, [.leverageOutOfRange(maximum: 25)])
        XCTAssertEqual(evaluate(try solTicket(leverage: 0)).issues, [.leverageOutOfRange(maximum: 25)])
        XCTAssertEqual(evaluate(try solTicket(leverage: 25)).issues, [])
    }

    func testLimitOrderUsesItsOwnPrice() throws {
        let state = evaluate(try solTicket(kind: .limit(price: 180)))
        XCTAssertEqual(state.preview?.entryPrice, 180)
        XCTAssertEqual(evaluate(try solTicket(kind: .limit(price: 0))).issues, [.limitPriceMissing])
        let protected = try solTicket(kind: .limit(price: 180), autoClose: AutoClose(takeProfit: 185, stopLoss: 179))
        XCTAssertEqual(evaluate(protected).issues, [])
    }

    func testAutoCloseAgainstTheReferencePrice() throws {
        let wrong = evaluate(try solTicket(autoClose: AutoClose(takeProfit: 180, stopLoss: 190)))
        XCTAssertEqual(
            wrong.issues, [.takeProfitWrongSide(referencePrice: mark), .stopLossWrongSide(referencePrice: mark)]
        )
        let beyond = evaluate(try solTicket(autoClose: AutoClose(stopLoss: 150)))
        XCTAssertEqual(beyond.issues, [.stopLossBeyondLiquidation(liquidationPrice: .exact("150.54305"))])
        let short = evaluate(try solTicket(.short, autoClose: AutoClose(takeProfit: 170, stopLoss: 200)))
        XCTAssertEqual(short.issues, [])
        XCTAssertEqual(short.preview?.takeProfitResult?.cents, .exact("31.84"))
    }

    /// On an open position the reference is the mark, and a stop past the entry keeps a profit.
    func testAutoCloseOnAnOpenPosition() throws {
        let sol = try XCTUnwrap(DemoData.snapshots.first { $0.position.id == "demo-sol-long" })
        let keeps = TicketValidator.checkPositionAutoClose(sol, autoClose: AutoClose(stopLoss: 185))
        XCTAssertEqual(keeps.issues, [])
        XCTAssertEqual(keeps.notices.count, 1)
        if case .stopLossKeepsProfit(let amount)? = keeps.notices.first {
            XCTAssertEqual(NumberFormat.signedDollars(amount), "+$4.99")
        } else {
            XCTFail("Expected a notice that the stop keeps a profit")
        }
        let doge = try XCTUnwrap(DemoData.snapshots.first { $0.position.id == "demo-doge-long" })
        let above = TicketValidator.checkPositionAutoClose(doge, autoClose: AutoClose(stopLoss: .exact("0.2300")))
        XCTAssertEqual(above.issues, [.stopLossWrongSide(referencePrice: .exact("0.2214"))])
        XCTAssertEqual(above.notices, [])
    }

    func testSeveralIssuesAreReportedTogether() throws {
        let state = evaluate(try solTicket(amount: 5000, autoClose: AutoClose(stopLoss: 100)))
        XCTAssertEqual(state.issues.count, 2)
        XCTAssertNotNil(state.preview)
    }

    /// The original design showed $15 at 5X as a $350 position. It is $75.
    func testPenguReviewFromTheOriginalDesign() throws {
        let pengu = try XCTUnwrap(DemoData.market("PENGU-USD"))
        let ticket = OrderTicket(market: pengu, direction: .long, amount: 15, leverage: 5)
        XCTAssertEqual(TicketValidator.evaluate(ticket, available: available, rules: rules).preview?.size, 75)
    }
}
