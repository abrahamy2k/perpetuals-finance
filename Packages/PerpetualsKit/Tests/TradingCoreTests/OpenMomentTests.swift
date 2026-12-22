import Foundation
import XCTest

@testable import TradingCore

final class OpenMomentTests: XCTestCase {
    private func expect(_ distance: String, _ instants: [Int], line: UInt = #line) {
        let steps = OpenMoment(distance: .exact(distance)).steps.map(\.at)
        XCTAssertEqual(steps.count, instants.count, line: line)
        for (step, instant) in zip(steps, instants) {
            XCTAssertEqual(Double(step), Double(instant), accuracy: 3, line: line)
        }
    }

    /// Two light ticks and a firm one is Safe, one and a firm one is Caution, the firm one alone is Danger. Then the
    /// rows, 100 ms after the figure. The specification's instants, for its distances to one decimal.
    func testTheInstantsOfTheThreeStates() {
        expect("0.179", [250, 316, 568, 668])
        expect("0.025", [231, 286, 386])
        expect("0.012", [263, 363])
    }

    func testEventsComeInOrderAndTheWholeEndsInsideNineHundred() {
        for distance in ["0.004", "0.02", "0.021", "0.05", "0.12", "0.2", "0.6"] {
            let moment = OpenMoment(distance: .exact(distance))
            XCTAssertEqual(moment.steps.map(\.at), moment.steps.map(\.at).sorted(), distance)
            XCTAssertEqual(moment.steps.suffix(2).map(\.event), [.landing, .following], distance)
            XCTAssertLessThanOrEqual(moment.end, 960, distance)
        }
        XCTAssertEqual(OpenMoment(distance: .exact("0.6")).fraction, 1)
    }

    func testTheCurveLeavesFromRestAndComesToRest() {
        XCTAssertEqual(OpenMoment.time(for: 0), 0, accuracy: 1e-6)
        XCTAssertEqual(OpenMoment.time(for: 0.5), 0.5, accuracy: 0.01)
        XCTAssertEqual(OpenMoment.time(for: 1), 1, accuracy: 1e-6)
    }

    func testLeavingIsOverInHalfASecond() {
        XCTAssertLessThanOrEqual(LeaveMoment.travelDelay + LeaveMoment.travel, LeaveMoment.end)
        XCTAssertLessThanOrEqual(LeaveMoment.rowDelay + LeaveMoment.row, LeaveMoment.end)
        XCTAssertLessThan(LeaveMoment.out, LeaveMoment.rowDelay)
    }
}
