import XCTest

@testable import TradingCore

/// The grips of Auto close never cover each other, and the words of a reference give way to those of a line.
final class AutoCloseLayoutTests: XCTestCase {
    private func grips(_ take: Double, _ stop: Double, _ direction: Direction = .long) -> [Double] {
        let places = AutoCloseLayout.grips(
            lines: [.takeProfit: take, .stopLoss: stop], direction: direction, height: 220)
        return [places[.takeProfit] ?? -1, places[.stopLoss] ?? -1]
    }

    func testGripsWithRoomStayOnTheirLines() {
        XCTAssertEqual(grips(60, 120), [60, 120])
        XCTAssertEqual(grips(60, 88), [60, 88])
        XCTAssertEqual(AutoCloseLayout.grips(lines: [.stopLoss: 4], direction: .long, height: 220), [.stopLoss: 4])
    }

    func testCloseGripsMoveApartByTheSame() {
        XCTAssertEqual(grips(100, 110), [91, 119])
        XCTAssertEqual(grips(110, 100, .short), [119, 91])
    }

    func testOnTheSameLineTheGainsOfALongAreAbove() {
        XCTAssertEqual(grips(100, 100), [86, 114])
        XCTAssertEqual(grips(100, 100, .short), [114, 86])
    }

    func testAtTheEdgesBothStayWhole() {
        XCTAssertEqual(grips(2, 6), [12, 40])
        XCTAssertEqual(grips(214, 219), [180, 208])
    }

    /// Whatever the lines do, 28 between centres and 12 to the edges.
    func testNoPairIsEverCloser() {
        for take in stride(from: 0.0, through: 220, by: 5) {
            for stop in stride(from: 0.0, through: 220, by: 5) where abs(take - stop) < 28 {
                let places = grips(take, stop)
                XCTAssertEqual(abs(places[0] - places[1]), 28, accuracy: 0.001)
                XCTAssertGreaterThanOrEqual(places.min() ?? 0, 12)
                XCTAssertLessThanOrEqual(places.max() ?? 0, 208)
            }
        }
    }

    func testWordsGiveWayOnlyWhereTheyMeet() {
        let line = AutoCloseLayout.Words(top: 100, left: 150)
        XCTAssertTrue(AutoCloseLayout.isCovered(top: 110, right: 160, by: [line]))
        XCTAssertTrue(AutoCloseLayout.isCovered(top: 116, right: 150, by: [line]))
        XCTAssertFalse(AutoCloseLayout.isCovered(top: 117, right: 160, by: [line]))
        XCTAssertFalse(AutoCloseLayout.isCovered(top: 110, right: 149, by: [line]))
        // Not measured yet.
        XCTAssertFalse(AutoCloseLayout.isCovered(top: 100, right: 0, by: [.init(top: 100, left: 0)]))
    }
}
