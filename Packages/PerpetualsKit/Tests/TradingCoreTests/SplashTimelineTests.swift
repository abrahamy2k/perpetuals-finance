import XCTest

@testable import TradingCore

final class SplashTimelineTests: XCTestCase {
    /// The mark is in and has rested 400 ms before Home comes.
    func testTheMarkIsSeenAtRest() {
        XCTAssertEqual(SplashTimeline.seen(reduceMotion: false), 1_150)
        XCTAssertEqual(SplashTimeline.seen(reduceMotion: true), 400)
    }

    func testBlocksComeInReadingOrderAndEndInsideEightHundred() {
        let delays = HomeEntrance.allCases.map(\.delay)
        XCTAssertEqual(delays, [0, 50, 100, 150, 200, 250, 300, 350])
        XCTAssertEqual(HomeEntrance.allCases.last, .dock)
        XCTAssertLessThanOrEqual(HomeEntrance.end, 800)
    }
}
