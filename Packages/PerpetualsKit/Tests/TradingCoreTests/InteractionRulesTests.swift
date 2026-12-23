import XCTest

@testable import TradingCore

final class OpenTimelineTests: XCTestCase {
    private func timeline(_ distance: String) -> OpenTimeline { OpenTimeline(distance: .exact(distance)) }

    func testSafeClearsBothThresholdsThenLands() {
        let line = timeline("0.179")
        XCTAssertEqual(line.target, 0.895, accuracy: 0.0001)
        XCTAssertEqual(line.draw, 536)
        XCTAssertEqual(line.crossings.map(\.milliseconds), [250, 316])
        XCTAssertEqual(line.crossings.map(\.threshold), [.danger, .caution])
        XCTAssertEqual([line.land, line.follow, line.end], [567, 667, 867])
    }

    func testCautionAndDangerAreShorter() {
        XCTAssertEqual(timeline("0.025").crossings, [.init(threshold: .danger, milliseconds: 233)])
        XCTAssertEqual(timeline("0.025").land, 286)
        XCTAssertEqual(timeline("0.012").crossings, [])
        XCTAssertEqual(timeline("0.012").land, 261)
    }

    func testAThresholdThatIsOnlyReachedIsNotCleared() {
        XCTAssertEqual(timeline("0.02").crossings, [])
        XCTAssertEqual(timeline("0.05").crossings.map(\.threshold), [.danger])
    }

    func testPinsPastTheScaleAndHoldsAtZero() {
        XCTAssertEqual(timeline("0.45"), timeline("0.2"))
        XCTAssertLessThanOrEqual(timeline("0.45").end, 910)
        XCTAssertEqual(timeline("0").draw, 160)
        XCTAssertEqual(timeline("0").crossings, [])
    }

    func testKeepsItsOrderAtEveryDistance() {
        for tenth in stride(from: 1, through: 250, by: 1) {
            let line = OpenTimeline(distance: Decimal(tenth) / 1_000)
            let instants =
                [OpenTimeline.delay] + line.crossings.map(\.milliseconds) + [line.land, line.follow, line.end]
            XCTAssertEqual(instants, instants.sorted(), "\(tenth)")
        }
    }
}

final class HoldToSendTests: XCTestCase {
    private func run(_ events: HoldToSend.Event...) -> (state: HoldToSend, sent: Int) {
        var state = HoldToSend.rest
        var sent = 0
        for event in events where state.handle(event) { sent += 1 }
        return (state, sent)
    }

    func testSendsOnceWhatWasHeld() {
        let held = run(.down(at: 0), .filled(at: 0.7), .filled(at: 0.8), .up(at: 0.9))
        XCTAssertEqual(held.sent, 1)
        XCTAssertEqual(held.state, .rest)
        XCTAssertEqual(run(.down(at: 0), .filled(at: 0.69)).sent, 0)
    }

    func testLettingGoEarlySendsNothing() {
        let early = run(.down(at: 0), .up(at: 0.65), .filled(at: 0.7))
        XCTAssertEqual(early.sent, 0)
        XCTAssertEqual(early.state, .short)
        XCTAssertEqual(run(.down(at: 0), .lost, .filled(at: 1)).sent, 0)
    }

    func testATapAsksAndAnAbandonedHoldExplains() {
        XCTAssertEqual(run(.down(at: 0), .up(at: 0.29)).state, .asking(since: 0.29))
        XCTAssertEqual(run(.down(at: 0), .up(at: 0.3)).state, .short)
        XCTAssertEqual(run(.down(at: 0), .up(at: 0.3), .hintOver).state, .rest)
    }

    func testTheAnswerCountsOnlyAfterThePause() {
        XCTAssertEqual(run(.press(began: 0, at: 0), .press(began: 0.69, at: 0.69)).sent, 0)
        XCTAssertEqual(run(.press(began: 0, at: 0), .press(began: 0.65, at: 0.72)).sent, 0)
        XCTAssertEqual(run(.press(began: 0, at: 0), .press(began: 0.7, at: 0.75)).sent, 1)
    }

    func testAChangeOfTheOrderEndsEveryPhase() {
        XCTAssertEqual(run(.down(at: 0), .changed, .filled(at: 2)).sent, 0)
        XCTAssertEqual(run(.press(began: 0, at: 0), .changed, .press(began: 2, at: 2)).sent, 0)
        XCTAssertEqual(run(.press(began: 0, at: 0), .dismissed).state, .rest)
    }
}

final class AutoCloseDragTests: XCTestCase {
    private func basis(
        _ direction: Direction = .long,
        mark: String = "187.01",
        liquidation: String = "150.55",
        entry: String? = nil,
        leverage: Int = 5
    ) -> AutoCloseBasis {
        AutoCloseBasis(
            direction: direction, referencePrice: .exact(mark), leverage: leverage,
            liquidationPrice: .exact(liquidation), size: 350, entryPrice: entry.map { .exact($0) })
    }

    func testWhereALineMayRest() {
        let long = AutoCloseDrag(basis: basis())
        XCTAssertEqual(long.ranges[.takeProfit], 1...20)
        XCTAssertEqual(long.ranges[.stopLoss], -19...(-1))
        XCTAssertEqual([long.rest(.takeProfit), long.rest(.stopLoss)], [3, -3])
        XCTAssertEqual(NumberFormat.price(long.price(at: 10)), "$205.71")
        // A winning position: the stop may keep part of the gain, up to the price.
        let winning = AutoCloseDrag(basis: basis(entry: "180"))
        XCTAssertEqual(winning.ranges[.stopLoss]?.upperBound, 3)
        XCTAssertEqual(winning.ranges[.takeProfit]?.lowerBound, 4)
    }

    func testAShortIsTheOtherWayUp() {
        let short = AutoCloseDrag(basis: basis(.short, liquidation: "222.65"))
        XCTAssertEqual(short.ranges[.takeProfit], 1...20)
        XCTAssertEqual(short.ranges[.stopLoss], -19...(-1))
        XCTAssertLessThan(short.price(at: 1), .exact("187.01"))
        // At 1X there is no price past zero.
        let slow = AutoCloseDrag(basis: basis(.short, liquidation: "370", leverage: 1))
        XCTAssertEqual(slow.ranges[.takeProfit]?.upperBound, 19)
    }

    func testTheFingerIsStoppedAndTold() {
        let drag = AutoCloseDrag(basis: basis())
        XCTAssertEqual(drag.stop(.stopLoss, target: -0.274), .init(step: -5, against: nil, reason: nil))
        XCTAssertEqual(
            drag.stop(.stopLoss, target: -3),
            .init(step: -19, against: .liquidation, reason: "Set it above $150.55, where it is liquidated."))
        XCTAssertEqual(
            drag.stop(.stopLoss, target: 0.4),
            .init(step: -1, against: .current, reason: "Set it below the current price, $187.01."))
        XCTAssertEqual(drag.stop(.takeProfit, target: 4), .init(step: 20, against: nil, reason: nil))
    }

    func testNothingFitsNextToLiquidationAndTheScaleFollowsAGain() {
        let close = AutoCloseDrag(basis: basis(mark: "150.60", entry: "187.01"))
        XCTAssertNil(close.ranges[.stopLoss])
        XCTAssertNil(close.stop(.stopLoss, target: 0))
        XCTAssertEqual(AutoCloseDrag(basis: basis(mark: "240", entry: "187.01")).top, 40)
    }

    func testVoiceOverMovesOneStep() {
        let drag = AutoCloseDrag(basis: basis())
        XCTAssertEqual(drag.next(.takeProfit, from: drag.price(at: 10), up: true), 11)
        XCTAssertEqual(drag.next(.takeProfit, from: drag.price(at: 10), up: false), 9)
        XCTAssertEqual(drag.next(.takeProfit, from: drag.price(at: 20), up: true), 20)
        XCTAssertEqual(drag.next(.stopLoss, from: .exact("178"), up: false), -5)
    }
}
