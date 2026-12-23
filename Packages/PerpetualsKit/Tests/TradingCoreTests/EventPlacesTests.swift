import XCTest

@testable import TradingCore

/// An event is told over a sheet or a result only where it hides nothing.
final class EventPlacesTests: XCTestCase {
    private let screen = 874.0
    private let bottom = 122.0

    private func told(_ places: EventPlaces, on height: Double? = nil) -> Bool {
        telling(places, on: height, cannotWait: false) == .whole
    }

    private func telling(
        _ places: EventPlaces, on height: Double? = nil, cannotWait: Bool = true
    ) -> EventPlaces.Telling {
        places.telling(endingAt: bottom, screenHeight: height ?? screen, cannotWait: cannotWait)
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

    /// Text so large that the sheet would lose its buttons: it does not move, and the event waits.
    func testASheetGivesNoMoreThanItCan() {
        var places = EventPlaces()
        places.set(.sheet(height: 804, makesRoom: true), isBusy: false, for: "a")
        // The largest text: four lines, and the title starts under them.
        XCTAssertEqual(places.telling(endingAt: 255, screenHeight: screen, cannotWait: false), .whole)
        XCTAssertEqual(places.room(for: "a", endingAt: 255, screenHeight: screen), 201)
        XCTAssertEqual(places.telling(endingAt: 317, screenHeight: screen, cannotWait: false), .waits)
        XCTAssertEqual(places.telling(endingAt: 317, screenHeight: screen, cannotWait: true), .tight)
        XCTAssertEqual(places.room(for: "a", endingAt: 317, screenHeight: screen), 0)
    }

    /// A liquidation is told whole where there is room and small where there is none. It waits for an answer only.
    func testALiquidationAlwaysFindsAPlace() {
        var places = EventPlaces()
        XCTAssertEqual(telling(places), .waits, "Nothing is covered: it has its usual place")
        places.set(.sheet(height: 640, makesRoom: false), isBusy: false, for: "a")
        XCTAssertEqual(telling(places), .whole)
        XCTAssertEqual(telling(places, on: 667), .tight)
        places.set(.sheet(height: 640, makesRoom: false), isBusy: true, for: "a")
        XCTAssertEqual(telling(places, on: 667), .waits)
        places.set(.screen(titleTop: 28), isBusy: false, for: "b")
        XCTAssertEqual(telling(places), .waits)
        places.remove("a")
        XCTAssertEqual(telling(places), .whole)
        XCTAssertEqual(telling(places, on: 320), .tight)
        places.set(.screen(titleTop: 28), isBusy: true, for: "b")
        XCTAssertEqual(telling(places), .waits, "An opening being drawn")
    }

    /// The title of a result moves down as far as it has to, and no further than its buttons allow.
    func testAResultMovesDown() {
        var places = EventPlaces()
        places.set(.screen(titleTop: 177), isBusy: false, for: "a")
        XCTAssertTrue(told(places))
        XCTAssertEqual(places.room(for: "a", endingAt: bottom, screenHeight: screen), 0)
        places.set(.screen(titleTop: 70), isBusy: false, for: "a")
        XCTAssertTrue(told(places))
        XCTAssertEqual(places.room(for: "a", endingAt: bottom, screenHeight: screen), 60)
        places.set(.screen(titleTop: 41), isBusy: false, for: "a")
        XCTAssertEqual(places.room(for: "a", endingAt: bottom, screenHeight: screen), 89)
        XCTAssertFalse(told(places, on: 280))
        XCTAssertEqual(telling(places, on: 280), .tight)
    }
}
