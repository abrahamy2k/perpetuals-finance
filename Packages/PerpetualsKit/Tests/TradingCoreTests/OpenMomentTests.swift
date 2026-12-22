import Foundation
import XCTest

@testable import TradingCore

final class OpenMomentTests: XCTestCase {
    private func instants(_ distance: String) -> [Int] {
        OpenMoment(distance: .exact(distance)).steps.map(\.at)
    }

    /// Two light ticks and a firm one is Safe, one and a firm one is Caution, the firm one alone is Danger. Then the
    /// rows, 100 ms after the figure. The same instants as web, to the millisecond.
    func testTheInstantsOfTheThreeStates() {
        XCTAssertEqual(instants("0.179"), [250, 316, 567, 667])
        XCTAssertEqual(instants("0.025"), [233, 286, 386])
        XCTAssertEqual(instants("0.012"), [261, 361])
        XCTAssertEqual(["0.179", "0.025", "0.012"].map { OpenMoment(distance: .exact($0)).end }, [867, 586, 561])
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
