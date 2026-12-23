import XCTest

@testable import TradingCore

/// What each ending says, in the words of its one screen.
final class EndingTests: XCTestCase {
    private func text(_ ending: Ending) -> [String] {
        [ending.title, ending.figure] + ending.lines + ending.rows.map { "\($0.name) \($0.value)" } + ending.notes
    }

    private func closed(_ marks: [String: Decimal], _ id: String) throws -> Ending {
        var account = DemoAccount()
        account.process(marks: marks)
        return Ending(try XCTUnwrap(account.closed[id]))
    }

    func testATakeProfit() throws {
        let ending = try closed(["SOL-USD": 201], "demo-sol-long")
        XCTAssertEqual(
            text(ending),
            [
                "SOL take profit filled", "+$34.63", "result", "after fees", "Price $200.64",
                "Back to available $104.81", "Margin $70.00",
            ])
        XCTAssertEqual(ending.tone, .gain)
        XCTAssertEqual(ending.spoken, "+$34.63, result after fees")
    }

    func testAStopLoss() throws {
        let ending = try closed(["SOL-USD": 173], "demo-sol-long")
        XCTAssertEqual(ending.title, "SOL stop loss filled")
        XCTAssertEqual(ending.rows.first, Ending.Row("Price", "$173.28"))
        XCTAssertEqual(ending.tone, .loss)
    }

    /// The margin is lost and nothing is told as a refund.
    func testALiquidation() throws {
        let ending = try closed(["DOGE-USD": .exact("0.2100")], "demo-doge-long")
        XCTAssertEqual(
            text(ending),
            [
                "DOGE long liquidated", "\u{2212}$200.00", "margin", "lost", "Liquidation price $0.2118",
                "Your other funds were not affected.",
            ])
        XCTAssertFalse(text(ending).contains { $0.contains("$0.00") })
    }

    func testClosedByThePerson() throws {
        var account = DemoAccount()
        let estimate = account.close(
            positionID: "demo-sol-long", share: 1, markPrice: .exact("187.01"), rules: DemoData.rules)
        XCTAssertNotNil(estimate)
        let ending = Ending(try XCTUnwrap(account.closed["demo-sol-long"]))
        XCTAssertEqual(ending.title, "Long SOL closed")
        XCTAssertEqual(ending.rows.map(\.name), ["Back to available", "Margin"])
        XCTAssertEqual(ending.lines, ["result", "after fees"])
    }

    func testALimitPlaced() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let limit = OrderPreview(
            ticket: OrderTicket(market: sol, direction: .long, kind: .limit(price: 180), leverage: 5),
            amount: 70, rules: DemoData.rules)
        XCTAssertEqual(
            text(Ending(placed: limit)),
            [
                "SOL limit long placed", "$180.00", "opens", "if reached", "Size $350.00", "Margin $70.00",
                "Liquidation price $144.90", "Fee when it opens $0.18",
            ])
    }

    func testEverySend() throws {
        let address = try XCTUnwrap(ArbitrumAddress("0x8f3C2b7E41d09A6c5B1e2F7D3a4C9e0B5d6aA91e"))
        let quote = SendQuote(amount: 250, available: .exact("1950.14"), address: address)
        func send(_ outcome: SendOutcome) -> Ending { Ending(outcome, quote, available: .exact("1699.14")) }
        let to = ["$250.00", "to", "0x8f3C\u{2026}A91e"]
        XCTAssertEqual(
            text(send(.sent)),
            ["USDC sent"] + to + ["Network fee $1.00", "Total $251.00", "Available $1,699.14"])
        // The amount that did not leave is quiet. Each sentence has its line.
        XCTAssertEqual(text(send(.notSent)), ["Not sent"] + to + ["Nothing was charged.\nCheck your connection."])
        XCTAssertEqual(
            text(send(.rejected)), ["Not sent"] + to + ["The network did not accept it.\nNothing was charged."])
        XCTAssertEqual(text(send(.unknown)), ["No answer yet"] + to + ["It may have been sent. Follow it in Wallet."])
        XCTAssertEqual(SendOutcome.allCases.map { send($0).tone }, [.plain, .quiet, .quiet, .plain])
    }
}
