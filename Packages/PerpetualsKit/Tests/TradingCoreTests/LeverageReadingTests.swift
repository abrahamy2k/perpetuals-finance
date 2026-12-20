import XCTest

@testable import TradingCore

final class LeverageReadingTests: XCTestCase {
    private func market(_ symbol: String) throws -> Market {
        try XCTUnwrap(DemoData.market(symbol))
    }

    func testSOLAtFiveXIsSafe() throws {
        let reading = LeverageReading(
            market: try market("SOL-USD"), direction: .long, leverage: 5, margin: 70, rules: DemoData.rules
        )
        XCTAssertEqual(reading.ticketLine, "19.5% to liquidation \u{00B7} Liquidation at $150.55")
        XCTAssertEqual(reading.stateWord, "Safe")
        XCTAssertNil(reading.reasonText)
        XCTAssertEqual(reading.sizeText, "Size $350.00")
        XCTAssertEqual(reading.accessibilityValue, "5X. Liquidation price $150.55, 19.5% below.")
    }

    func testSOLAtMaxIsCaution() throws {
        let reading = LeverageReading(
            market: try market("SOL-USD"), direction: .long, leverage: 25, margin: 70, rules: DemoData.rules
        )
        XCTAssertEqual(reading.distanceText, "3.5%")
        XCTAssertEqual(reading.liquidationText, "Liquidation at $180.47")
        XCTAssertEqual(reading.state, .caution)
        XCTAssertEqual(reading.reasonText, "Under 5% from liquidation.")
        XCTAssertEqual(reading.sizeText, "Size $1,750.00")
        XCTAssertEqual(reading.accessibilityValue, "25X. Liquidation price $180.47, 3.5% below. Caution.")
    }

    func testBTCAtEightyXIsDanger() throws {
        let reading = LeverageReading(
            market: try market("BTC-USD"), direction: .long, leverage: 80, margin: 70, rules: DemoData.rules
        )
        XCTAssertEqual(reading.ticketLine, "0.75% to liquidation \u{00B7} Liquidation at $117,256.65")
        XCTAssertEqual(reading.state, .danger)
        XCTAssertEqual(reading.reasonText, "Under 2% from liquidation.")
        XCTAssertEqual(reading.sizeText, "Size $5,600.00")
    }

    func testThresholds() throws {
        let sol = try market("SOL-USD")
        let btc = try market("BTC-USD")
        func state(_ market: Market, _ leverage: Int) -> RiskState {
            LeverageReading(market: market, direction: .long, leverage: leverage, margin: nil, rules: DemoData.rules)
                .state
        }
        XCTAssertEqual(state(sol, 18), .safe)
        XCTAssertEqual(state(sol, 19), .caution)
        XCTAssertEqual(state(btc, 40), .caution)
        XCTAssertEqual(state(btc, 41), .danger)
    }

    func testShortAndClamp() throws {
        let sol = try market("SOL-USD")
        let short = LeverageReading(market: sol, direction: .short, leverage: 5, margin: 70, rules: DemoData.rules)
        XCTAssertEqual(short.liquidationText, "Liquidation at $223.47")
        let clamped = LeverageReading(market: sol, direction: .long, leverage: 99, margin: nil, rules: DemoData.rules)
        XCTAssertEqual(clamped.leverage, 25)
        XCTAssertEqual(clamped.sizeText, "Size $0.00")
    }

    func testChipsClampToTheMarket() {
        XCTAssertEqual(LeverageReading.chips(maximum: 25).map(\.leverage), [1, 2, 5, 10, 25])
        XCTAssertEqual(LeverageReading.chips(maximum: 5).map(\.leverage), [1, 2, 5, 5, 5])
    }

    func testTicketCopy() {
        XCTAssertEqual(
            TicketCopy.message(for: .aboveAvailable(available: DemoData.account.available)),
            "You have $1,950.14 available. Add funds or lower the amount."
        )
        XCTAssertEqual(TicketCopy.message(for: .belowMinimum(minimumMargin: 10)), "The smallest margin is $10.00.")
        XCTAssertEqual(TicketCopy.subtitle(direction: .long, price: Decimal.exact("187.01")), "Long \u{00B7} $187.01")
    }
}

final class TradeDemoTests: XCTestCase {
    func testChartEndsAtTheMarkAndRepeats() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let chart = TradeDemo.chart(for: sol)
        XCTAssertEqual(chart.count, 48)
        XCTAssertEqual(chart.last ?? 0, 187.01, accuracy: 0.0001)
        XCTAssertEqual(chart.first ?? 0, 187.01 / (1 - 0.0075), accuracy: 0.0001)
        XCTAssertEqual(chart, TradeDemo.chart(for: sol))
    }

    func testPickerListsAreDemoMarkets() {
        for ticker in TradeDemo.recent + TradeDemo.topMovers {
            XCTAssertNotNil(DemoData.market("\(ticker)-USD"), ticker)
        }
    }
}

final class StartingLeverageTests: XCTestCase {
    /// The ticket opens at the open position's leverage when that opens Safe, otherwise 3X.
    func testSeededFromTheDemoPositions() throws {
        func start(_ symbol: String) throws -> Int {
            let market = try XCTUnwrap(DemoData.market(symbol))
            let last = DemoData.positions.first { $0.marketSymbol == symbol }?.leverage
            return OrderTicket.rememberedLeverage(last: last, rules: DemoData.rules, maximum: market.maxLeverage)
        }
        XCTAssertEqual(try start("SOL-USD"), 5)
        XCTAssertEqual(try start("ETH-USD"), 10)
        XCTAssertEqual(try start("BTC-USD"), 3)
        XCTAssertEqual(OrderTicket.rememberedLeverage(last: 25, rules: DemoData.rules, maximum: 25), 3)
    }
}
