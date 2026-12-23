import XCTest

@testable import TradingCore

final class TriggerTests: XCTestCase {
    private var sol: Position { DemoData.positions[0] }

    func testLiquidationComesFirst() {
        XCTAssertEqual(
            Trigger.check(sol, mark: 146, rules: DemoData.rules),
            .liquidated(price: sol.liquidationPrice(rules: DemoData.rules)))
        XCTAssertNil(Trigger.check(sol, mark: .exact("187.01"), rules: DemoData.rules))
    }

    func testTakeProfitAndStopLossOnTheMark() throws {
        guard case .takeProfit(let price, let estimate)? = Trigger.check(sol, mark: 201, rules: DemoData.rules) else {
            return XCTFail("expected take profit")
        }
        XCTAssertEqual(price, .exact("200.64"))
        XCTAssertEqual(NumberFormat.signedDollars(estimate.netPnL.cents), "+$34.81")
        guard case .stopLoss(let stop, _)? = Trigger.check(sol, mark: 173, rules: DemoData.rules) else {
            return XCTFail("expected stop loss")
        }
        XCTAssertEqual(stop, .exact("173.28"))
    }

    func testAccountProcessesTriggersAndFills() throws {
        var account = DemoAccount()
        let events = account.process(marks: ["SOL-USD": 201])
        XCTAssertEqual(events.triggered, ["demo-sol-long"])
        let summary = try XCTUnwrap(account.closed["demo-sol-long"])
        XCTAssertEqual(summary.title, "Closed by take profit")
        XCTAssertEqual(summary.body, "Result +$34.63 after fees. $104.81 back to available.")
        XCTAssertEqual(NumberFormat.dollars(account.available), "$2,054.95")

        var liquidated = DemoAccount()
        liquidated.process(marks: ["DOGE-USD": .exact("0.2100")])
        let doge = try XCTUnwrap(liquidated.closed["demo-doge-long"])
        XCTAssertEqual(doge.title, "Liquidated")
        XCTAssertEqual(
            doge.body,
            "DOGE long was liquidated at $0.2118. You lost the $200.00 margin on this position. "
                + "Your other funds were not affected."
        )
        XCTAssertEqual(liquidated.available, DemoData.account.available)
    }

    func testLimitFillsWhenTheMarkReachesIt() throws {
        let sol = try XCTUnwrap(DemoData.market("SOL-USD"))
        let preview = OrderPreview(
            ticket: OrderTicket(market: sol, direction: .long, kind: .limit(price: 180), leverage: 5),
            amount: 70, rules: DemoData.rules
        )
        var account = DemoAccount()
        account.place(preview)
        XCTAssertTrue(account.process(marks: ["SOL-USD": .exact("181")]).filled.isEmpty)
        let events = account.process(marks: ["SOL-USD": 180])
        XCTAssertEqual(events.filled.count, 1)
        XCTAssertEqual(events.limits.first?.text, "SOL limit long filled at $180.00.")
        XCTAssertTrue(account.orders.isEmpty)
        XCTAssertEqual(NumberFormat.dollars(account.available), "$1,879.96")
        XCTAssertEqual(account.positions.last?.entryPrice, 180)
    }

    func testRelativeTimes() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(RelativeTime.text(now.addingTimeInterval(-30), now: now), "Just now")
        XCTAssertEqual(RelativeTime.text(now.addingTimeInterval(-720), now: now), "12 min ago")
        XCTAssertEqual(RelativeTime.text(now.addingTimeInterval(-7_200), now: now), "2h ago")
        XCTAssertEqual(RelativeTime.text(now.addingTimeInterval(-93_600), now: now), "1d ago")
        XCTAssertEqual(RelativeTime.text(now.addingTimeInterval(-259_200), now: now), "3d ago")
        XCTAssertEqual(RelativeTime.lastUpdated(now.addingTimeInterval(-360), now: now), "Last updated 6 min ago.")
        let account = DemoAccount(now: now)
        XCTAssertEqual(account.history.first.flatMap { $0.at }.map { RelativeTime.text($0, now: now) }, "1h ago")
    }
}
