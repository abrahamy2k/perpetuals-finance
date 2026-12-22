import XCTest

@testable import TradingCore

/// The demo positions: SOL long at 5X winning, ETH short at 10X winning, DOGE long at 10X losing.
final class AutoCloseDragTests: XCTestCase {
    private func basis(_ index: Int, mark: Decimal? = nil) throws -> AutoCloseBasis {
        let position = DemoData.positions[index]
        let price = try XCTUnwrap(mark ?? DemoData.market(position.marketSymbol)?.price)
        return basis(position, mark: price, rules: DemoData.rules)
    }

    private func basis(_ position: Position, mark: Decimal, rules: TradingRules) -> AutoCloseBasis {
        AutoCloseBasis(
            direction: position.direction, referencePrice: mark, leverage: position.leverage,
            liquidationPrice: position.snapshot(markPrice: mark, rules: rules).liquidationPrice, size: position.size,
            entryPrice: position.entryPrice, margin: position.margin)
    }

    private func opened(_ direction: Direction, _ leverage: Int, entry: Decimal, symbol: String) -> Position {
        Position(
            id: "opened", marketSymbol: symbol, direction: direction, leverage: leverage, margin: 70,
            size: 70 * Decimal(leverage), entryPrice: entry)
    }

    /// The first refused step on each side of a range breaks a rule, and nothing inside it does.
    private func assertHugsTheRules(
        _ side: AutoCloseSide, _ basis: AutoCloseBasis, _ name: String, line: UInt = #line
    ) {
        guard let range = AutoCloseDrag.range(side, basis) else { return }
        func isAllowed(_ step: Int) -> Bool {
            let price = AutoCloseDrag.price(atStep: step, basis)
            let form = side == .takeProfit ? AutoClose(takeProfit: price) : AutoClose(stopLoss: price)
            return price > 0 && AutoCloseForm.issues(form, basis).isEmpty
        }
        XCTAssertTrue(range.allSatisfy(isAllowed), name, line: line)
        if range.lowerBound > -20 { XCTAssertFalse(isAllowed(range.lowerBound - 1), name, line: line) }
        if range.upperBound < AutoCloseDrag.topStep(basis) {
            XCTAssertFalse(isAllowed(range.upperBound + 1), name, line: line)
        }
    }

    func testAWinningLongMayKeepPartOfItsGain() throws {
        // +12.6% now, on an entry of $182.40.
        let sol = try basis(0)
        XCTAssertEqual(AutoCloseDrag.range(.takeProfit, sol), 3...20)
        let stop = try XCTUnwrap(AutoCloseDrag.range(.stopLoss, sol))
        XCTAssertEqual(stop.upperBound, 2)
        XCTAssertGreaterThan(AutoCloseDrag.price(atStep: 2, sol), .exact("182.40"))
        XCTAssertGreaterThan(AutoCloseDrag.price(atStep: stop.lowerBound, sol), sol.liquidationPrice)
        XCTAssertLessThanOrEqual(AutoCloseDrag.price(atStep: stop.lowerBound - 1, sol), sol.liquidationPrice)
    }

    func testAShortIsTheOtherWayUp() throws {
        let eth = try basis(1)
        let take = try XCTUnwrap(AutoCloseDrag.range(.takeProfit, eth))
        let stop = try XCTUnwrap(AutoCloseDrag.range(.stopLoss, eth))
        XCTAssertLessThan(AutoCloseDrag.price(atStep: take.lowerBound, eth), eth.referencePrice)
        XCTAssertGreaterThan(AutoCloseDrag.price(atStep: stop.upperBound, eth), eth.referencePrice)
        XCTAssertLessThan(AutoCloseDrag.price(atStep: stop.lowerBound, eth), eth.liquidationPrice)
        XCTAssertGreaterThanOrEqual(AutoCloseDrag.price(atStep: stop.lowerBound - 1, eth), eth.liquidationPrice)
        let scale = AutoCloseScale(eth)
        XCTAssertLessThan(scale.share(ofPrice: eth.liquidationPrice), scale.share(ofPrice: eth.returnBase))
        XCTAssertLessThan(scale.share(ofPrice: eth.returnBase), scale.share(ofReturn: 1))
        XCTAssertEqual(
            AutoCloseDrag.stop(.stopLoss, at: -3, eth, in: stop).reason,
            "This position is liquidated at \(NumberFormat.liquidationPrice(eth.liquidationPrice, direction: .short)), "
                + "before this stop loss. Set it below "
                + "\(NumberFormat.liquidationPrice(eth.liquidationPrice, direction: .short)).")
    }

    func testALosingPosition() throws {
        // DOGE at $0.2214 is 53.8% down on its margin.
        let doge = try basis(2)
        let take = try XCTUnwrap(AutoCloseDrag.range(.takeProfit, doge))
        let stop = try XCTUnwrap(AutoCloseDrag.range(.stopLoss, doge))
        XCTAssertEqual(take, -10...20)
        XCTAssertEqual(stop.upperBound, -11)
        XCTAssertEqual(Set((-10...20).map { AutoCloseDrag.price(atStep: $0, doge) }).count, 31)
        XCTAssertEqual(AutoCloseDrag.restStep(.takeProfit, in: take), 2)
        XCTAssertEqual(AutoCloseDrag.restStep(.stopLoss, in: stop), max(stop.lowerBound, -13))
    }

    func testInDangerLittleIsLeftAndThenNothing() throws {
        let doge = DemoData.positions[2]
        let liquidation = try basis(2).liquidationPrice
        let near = basis(doge, mark: liquidation * .exact("1.02"), rules: DemoData.rules)
        XCTAssertEqual(
            doge.snapshot(markPrice: near.referencePrice, rules: DemoData.rules).assessment.state, .danger)
        let stop = try XCTUnwrap(AutoCloseDrag.range(.stopLoss, near))
        XCTAssertLessThanOrEqual(stop.count, 4)
        let last = basis(doge, mark: liquidation * .exact("1.0001"), rules: DemoData.rules)
        XCTAssertNil(AutoCloseDrag.range(.stopLoss, last))
        XCTAssertNotNil(AutoCloseDrag.range(.takeProfit, last))
        var grip = AutoCloseGrip(side: .stopLoss, start: -0.9)
        let ask = try XCTUnwrap(grip.move(by: 0.3))
        XCTAssertNil(AutoCloseDrag.stop(ask, last))
    }

    /// Past +100% there is still a take profit to set, on a scale that moves in jumps.
    func testALargeGainRaisesTheTop() throws {
        // +150% on SOL: $182.40 × 1.3.
        let far = try basis(0, mark: .exact("237.12"))
        XCTAssertEqual(AutoCloseDrag.topStep(try basis(0)), 20)
        XCTAssertEqual(AutoCloseDrag.topStep(far), 40)
        XCTAssertEqual(AutoCloseDrag.topStep(try basis(0, mark: .exact("236.50"))), 40)
        XCTAssertEqual(AutoCloseDrag.range(.takeProfit, far), 31...40)
        XCTAssertEqual(AutoCloseDrag.range(.stopLoss, far)?.upperBound, 29)
    }

    func testAShortNeverAsksForAPriceUnderZero() {
        let short = basis(opened(.short, 1, entry: 100, symbol: "SOL-USD"), mark: 100, rules: DemoData.rules)
        XCTAssertEqual(AutoCloseDrag.range(.takeProfit, short)?.upperBound, 19)
    }

    func testAgreesWithTheRulesOnEveryMarket() {
        for market in DemoData.markets {
            for direction in [Direction.long, .short] {
                for leverage in Set([1, 3, market.maxLeverage]) {
                    let position = opened(direction, leverage, entry: market.price, symbol: market.symbol)
                    for move in ["0.995", "1", "1.004"] {
                        let basis = basis(position, mark: market.price * .exact(move), rules: DemoData.rules)
                        for side in AutoCloseSide.allCases {
                            assertHugsTheRules(side, basis, "\(market.symbol) \(direction) \(leverage)X \(move)")
                        }
                    }
                }
            }
        }
    }

    func testTheFingerIsStoppedAndToldWhy() throws {
        let sol = try basis(0)
        let stop = try XCTUnwrap(AutoCloseDrag.range(.stopLoss, sol))
        let take = try XCTUnwrap(AutoCloseDrag.range(.takeProfit, sol))
        XCTAssertEqual(
            AutoCloseDrag.stop(.stopLoss, at: -0.274, sol, in: stop), .init(step: -5, against: nil, reason: nil))
        XCTAssertEqual(AutoCloseDrag.stop(.stopLoss, at: -0.276, sol, in: stop).step, -6)
        let up = AutoCloseDrag.stop(.stopLoss, at: 0.2, sol, in: stop)
        XCTAssertEqual(up.step, 2)
        XCTAssertEqual(up.against, .current)
        XCTAssertEqual(
            up.reason,
            "A stop loss on a long must be below the current price, $187.01. At $187.87 it would close at once.")
        XCTAssertEqual(AutoCloseDrag.stop(.stopLoss, at: 3, sol, in: stop), up)
        let down = AutoCloseDrag.stop(.stopLoss, at: -2, sol, in: stop)
        XCTAssertEqual(down.step, stop.lowerBound)
        XCTAssertEqual(down.against, .liquidation)
        XCTAssertEqual(
            down.reason, "This position is liquidated at $146.84, before this stop loss. Set it above $146.84.")
        XCTAssertEqual(
            AutoCloseDrag.stop(.takeProfit, at: 0, sol, in: take).reason,
            "A take profit on a long must be above the current price, $187.01.")
        // The top of the scale is no rule: a higher one is typed.
        XCTAssertEqual(
            AutoCloseDrag.stop(.takeProfit, at: 4, sol, in: take), .init(step: 20, against: nil, reason: nil))
    }

    /// Halves round one way on both builds, also below zero.
    func testHalvesGoUp() {
        XCTAssertEqual(AutoCloseDrag.step(nearest: 0.125), 3)
        XCTAssertEqual(AutoCloseDrag.step(nearest: -0.125), -2)
    }

    func testTouchingALineChangesNothing() throws {
        let sol = try basis(0)
        // A typed stop at -27% stays there while the finger stays near it.
        var grip = AutoCloseGrip(side: .stopLoss, start: -0.27)
        XCTAssertNil(grip.move(by: 0))
        XCTAssertNil(grip.move(by: 0.02))
        XCTAssertEqual(grip.move(by: 0.05).flatMap { AutoCloseDrag.stop($0, sol) }?.step, -4)
        // Once it has moved, the step it came from is a step like the others.
        XCTAssertEqual(grip.move(by: 0).flatMap { AutoCloseDrag.stop($0, sol) }?.step, -5)
    }

    /// What was asked last is answered again at the price of now, so the reason never names an old price.
    func testTheReasonFollowsThePrice() throws {
        var grip = AutoCloseGrip(side: .stopLoss, start: -0.25)
        let ask = try XCTUnwrap(grip.move(by: 1))
        let first = AutoCloseDrag.stop(ask, try basis(0))
        XCTAssertEqual(first?.against, .current)
        XCTAssertEqual(first?.reason?.contains("$187.01"), true)
        let later = AutoCloseDrag.stop(ask, try basis(0, mark: .exact("190.40")))
        XCTAssertEqual(later?.reason?.contains("$190.40"), true)
        XCTAssertEqual(later?.step, 4)
    }

    func testTheScaleStaysStillAndHoldsWhatIsOffIt() throws {
        let sol = try basis(0)
        let scale = AutoCloseScale(sol)
        XCTAssertEqual(scale, AutoCloseScale(try basis(0, mark: .exact("180"))))
        for value in stride(from: -0.8, through: 1, by: 0.2) {
            XCTAssertEqual(scale.returnValue(atShare: scale.share(ofReturn: value)), value, accuracy: 1e-9)
        }
        // A typed take profit past the top makes room for itself, up to +300%.
        let typed = AutoCloseDrag.price(atStep: 30, sol)
        XCTAssertGreaterThan(AutoCloseScale(sol, takeProfit: typed).share(ofPrice: typed), 0)
        XCTAssertEqual(scale, AutoCloseScale(sol, takeProfit: AutoCloseDrag.price(atStep: 10, sol)))
        XCTAssertEqual(
            AutoCloseScale(sol, takeProfit: AutoCloseDrag.price(atStep: 80, sol)),
            AutoCloseScale(sol, takeProfit: AutoCloseDrag.price(atStep: 90, sol)))
        XCTAssertEqual(scale.share(ofReturn: 9), 0)
        XCTAssertEqual(scale.share(ofReturn: -9), 1)
        XCTAssertEqual(scale.share(ofPrice: Decimal.exact("200.64")), scale.share(ofReturn: 0.5), accuracy: 1e-9)
    }

    func testAnAdjustmentGoesToTheNextStep() throws {
        let sol = try basis(0)
        let stop = try XCTUnwrap(AutoCloseDrag.range(.stopLoss, sol))
        func next(_ value: Decimal?, up: Bool) -> AutoCloseDrag.Stop {
            let ask = AutoCloseDrag.adjusted(.stopLoss, from: value, up: up, sol, in: stop)
            return AutoCloseDrag.stop(.stopLoss, at: ask.target, sol, in: stop)
        }
        XCTAssertEqual(next(nil, up: true).step, -2)
        // $172.55 is -27% on the margin.
        XCTAssertEqual(next(.exact("172.55"), up: true).step, -5)
        XCTAssertEqual(next(.exact("172.55"), up: false).step, -6)
        for step in stop.dropLast() {
            XCTAssertEqual(next(AutoCloseDrag.price(atStep: step, sol), up: true).step, step + 1)
            XCTAssertEqual(next(AutoCloseDrag.price(atStep: step + 1, sol), up: false).step, step)
        }
        let past = next(AutoCloseDrag.price(atStep: 2, sol), up: true)
        XCTAssertEqual(past.step, 2)
        XCTAssertEqual(past.against, .current)
        XCTAssertNotNil(past.reason)
    }

    /// At 20X on a price near $1, 5% on the margin is a quarter of a cent: every adjustment still moves the price.
    func testAnAdjustmentAlwaysMovesThePrice() throws {
        let entry = Decimal.exact("1.05")
        let xrp = basis(opened(.long, 20, entry: entry, symbol: "XRP-USD"), mark: entry, rules: DemoData.rules)
        let take = try XCTUnwrap(AutoCloseDrag.range(.takeProfit, xrp))
        var price = AutoCloseDrag.price(atStep: take.lowerBound, xrp)
        var seen = [price]
        while seen.count < 40 {
            let ask = AutoCloseDrag.adjusted(.takeProfit, from: price, up: true, xrp, in: take)
            let next = AutoCloseDrag.price(atStep: try XCTUnwrap(AutoCloseDrag.stop(ask, xrp)).step, xrp)
            if next == price { break }
            price = next
            seen.append(price)
        }
        XCTAssertEqual(seen, seen.sorted())
        XCTAssertEqual(seen.last, AutoCloseDrag.price(atStep: 20, xrp))
        XCTAssertGreaterThan(seen.count, 3)
    }

    /// What is shown is the real price of the step, with the return of that price.
    func testFiguresAreThoseOfTheRoundedPrice() {
        let entry = Decimal.exact("55.92")
        let sol = basis(opened(.long, 5, entry: entry, symbol: "SOL-USD"), mark: entry, rules: DemoData.rules)
        let price = AutoCloseDrag.price(atStep: 15, sol)
        XCTAssertEqual(NumberFormat.price(price), "$64.31")
        XCTAssertEqual(NumberFormat.signedPercent(AutoCloseForm.returnOnMargin(atPrice: price, sol)), "+75.02%")
    }
}
