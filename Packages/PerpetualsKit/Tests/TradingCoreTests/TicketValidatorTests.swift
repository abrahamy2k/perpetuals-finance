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

    /// A limit on the wrong side of the price would open at once, and at the worse price.
    func testALimitWaitsOnItsOwnSideOfThePrice() throws {
        func issues(_ direction: Direction, _ price: String) throws -> [TicketIssue] {
            evaluate(try solTicket(direction, kind: .limit(price: .exact(price)))).issues
        }
        XCTAssertEqual(try issues(.long, "180.00"), [])
        XCTAssertEqual(try issues(.long, "187.01"), [])
        XCTAssertEqual(
            try issues(.long, "190.00"), [.limitWrongSide(limitPrice: 190, direction: .long, ticker: "SOL")])
        XCTAssertEqual(try issues(.short, "194.00"), [])
        XCTAssertEqual(try issues(.short, "187.01"), [])
        XCTAssertEqual(
            try issues(.short, "180.00"), [.limitWrongSide(limitPrice: 180, direction: .short, ticker: "SOL")])
    }

    /// The two prices are compared as they are shown: live marks have more decimals than the screen.
    func testALimitAtThePriceShownIsAccepted() throws {
        for (direction, mark) in [(Direction.long, "187.0051"), (.short, "187.0149")] {
            let preview = try XCTUnwrap(
                evaluate(try solTicket(direction, kind: .limit(price: .exact("187.01")))).preview)
            XCTAssertNil(TicketValidator.limitIssue(preview, marketPrice: .exact(mark), ticker: "SOL"))
        }
        let long = try XCTUnwrap(evaluate(try solTicket(kind: .limit(price: 180))).preview)
        XCTAssertNotNil(TicketValidator.limitIssue(long, marketPrice: .exact("179.99"), ticker: "SOL"))
        let market = try XCTUnwrap(evaluate(try solTicket()).preview)
        XCTAssertNil(TicketValidator.limitIssue(market, marketPrice: 1, ticker: "SOL"))
    }

    /// It starts 0.5% from the price, on its own side, rounded away from it: never on the wrong side.
    func testWhereALimitStarts() throws {
        for (price, long, short) in [
            ("57.41", "57.12", "57.70"), ("45309.60", "45083.05", "45536.15"), ("187.01", "186.07", "187.95"),
        ] {
            XCTAssertEqual(OrderTicket.startingLimit(price: .exact(price), direction: .long), .exact(long))
            XCTAssertEqual(OrderTicket.startingLimit(price: .exact(price), direction: .short), .exact(short))
        }
        for market in DemoData.markets {
            for direction in [Direction.long, .short] {
                let price = OrderTicket.startingLimit(price: market.price, direction: direction)
                let shown = market.price.rounded(scale: NumberFormat.priceScale(for: market.price))
                XCTAssertGreaterThanOrEqual(abs(price - shown) / shown, .exact("0.005"), market.symbol)
                XCTAssertEqual(price < shown, direction == .long, market.symbol)
                XCTAssertEqual(price, price.rounded(scale: NumberFormat.priceScale(for: price)), market.symbol)
            }
        }
    }

    func testTheWordsOfALimitOnTheWrongSide() {
        let long = TicketIssue.limitWrongSide(limitPrice: 190, direction: .long, ticker: "SOL")
        let short = TicketIssue.limitWrongSide(limitPrice: 180, direction: .short, ticker: "SOL")
        XCTAssertEqual(
            TicketCopy.message(for: long), "SOL is already below $190.00. Set a lower price or use Market.")
        XCTAssertEqual(
            TicketCopy.message(for: short), "SOL is already above $180.00. Set a higher price or use Market.")
        XCTAssertEqual(
            TicketCopy.limitNotPlaced(long), "Not placed. Nothing was charged. SOL is already below $190.00.")
        XCTAssertNil(TicketCopy.limitNotPlaced(.limitPriceMissing))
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
