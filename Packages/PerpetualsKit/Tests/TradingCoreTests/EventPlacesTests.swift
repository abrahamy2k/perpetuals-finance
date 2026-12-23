import XCTest

@testable import TradingCore

/// An event is told over a sheet or a result only where it hides nothing.
final class EventPlacesTests: XCTestCase {
    private let screen = 874.0
    private let bottom = 122.0

    private func told(_ places: EventPlaces, on height: Double? = nil) -> Bool {
        places.isTold(endingAt: bottom, screenHeight: height ?? screen)
    }

    func testNothingCoversTheTabs() {
        XCTAssertFalse(EventPlaces().isCovered)
        XCTAssertFalse(told(EventPlaces()))
    }

    /// Room above the sheet: it is told there and the sheet does not move. On a short screen it waits.
    func testASheetOfOneHeight() {
        var places = EventPlaces()
        places.set(.sheet(height: 640, makesRoom: false), isBusy: false, for: "a")
        XCTAssertTrue(places.isCovered)
        XCTAssertTrue(told(places))
        XCTAssertEqual(places.room(for: "a", endingAt: bottom, screenHeight: screen), 0)
        XCTAssertFalse(told(places, on: 667))
        // Exactly the gap is enough.
        places.set(.sheet(height: 736, makesRoom: false), isBusy: false, for: "a")
        XCTAssertTrue(told(places))
        places.set(.sheet(height: 736.5, makesRoom: false), isBusy: false, for: "a")
        XCTAssertFalse(told(places))
        places.remove("a")
        XCTAssertFalse(places.isCovered)
    }

    /// Large text: the sheet is full height and scrolls, so its content moves down under the event.
    func testAFullSheetMakesRoom() {
        var places = EventPlaces()
        places.set(.sheet(height: 804, makesRoom: true), isBusy: false, for: "a")
        XCTAssertTrue(told(places))
        XCTAssertEqual(places.room(for: "a", endingAt: bottom, screenHeight: screen), 68)
        XCTAssertEqual(places.room(for: "a", endingAt: 0, screenHeight: screen), 0, "No event, no room")
        // Half way up there is room already.
        places.set(.sheet(height: 420, makesRoom: true), isBusy: false, for: "a")
        XCTAssertEqual(places.room(for: "a", endingAt: bottom, screenHeight: screen), 0)
    }

    /// While something is sent it waits, also when another sheet lies over the one that sends.
    func testItWaitsWhileSomethingIsSent() {
        var places = EventPlaces()
        places.set(.sheet(height: 640, makesRoom: false), isBusy: true, for: "a")
        XCTAssertFalse(told(places))
        places.set(.sheet(height: 500, makesRoom: false), isBusy: false, for: "b")
        XCTAssertFalse(told(places))
        places.set(.sheet(height: 640, makesRoom: false), isBusy: false, for: "a")
        XCTAssertTrue(told(places))
        // Changing the one behind does not bring it to the front.
        places.set(.sheet(height: 860, makesRoom: false), isBusy: false, for: "a")
        XCTAssertTrue(told(places))
        places.remove("b")
        XCTAssertFalse(told(places))
    }

    func testAResultKeepsItsTitle() {
        var places = EventPlaces()
        places.set(.screen(titleTop: 177), isBusy: false, for: "a")
        XCTAssertTrue(told(places))
        places.set(.screen(titleTop: 110), isBusy: false, for: "a")
        XCTAssertFalse(told(places))
    }
}
