import XCTest

extension XCUIElement {
    /// As `waitForExistence`, which only looks for the first time after a whole second. This one looks at once: a tap
    /// already waits until the app is idle, so what it brings is there. Over all the tests it saves some minutes.
    @MainActor
    func appears(within seconds: TimeInterval) -> Bool {
        if exists { return true }
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            usleep(100_000)
            if exists {
                // It came by itself and not after a tap, so it can still be on its way in.
                usleep(400_000)
                return true
            }
        }
        return false
    }

    /// As `waitForNonExistence`, and looks at once too.
    @MainActor
    func disappears(within seconds: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while exists {
            guard Date() < end else { return false }
            usleep(100_000)
        }
        return true
    }

    /// Waits until the element's frame stops moving, so a capture never catches a presentation mid slide.
    @MainActor
    @discardableResult
    func waitUntilSettled(timeout: TimeInterval = 5) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        var last = frame
        var still = 0
        while Date() < end {
            usleep(150_000)
            let now = frame
            still = now == last ? still + 1 : 0
            last = now
            if still >= 3 {
                // The frame can report its final value before the slide ends on screen: give it half a second.
                usleep(500_000)
                return true
            }
        }
        return false
    }

    /// Scrolls the page up until the element ends above a line, then waits for it to stop: a tap on a page still moving
    /// only stops it.
    @MainActor
    func scrollAbove(_ line: CGFloat, in app: XCUIApplication) {
        var swipes = 0
        while !exists || frame.maxY > line, swipes < 8 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        waitUntilSettled()
    }

    /// Waits until the label holds a text.
    @MainActor
    func waitForLabel(containing text: String, timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if label.contains(text) { return true }
            usleep(200_000)
        }
        return label.contains(text)
    }

    /// Waits until the label no longer holds a text.
    @MainActor
    func waitForLabel(without text: String, timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if !label.contains(text) { return true }
            usleep(200_000)
        }
        return !label.contains(text)
    }
}

extension XCUIApplication {
    /// The one way the tests start the app. With no argument it would ask the venue for live prices, so a launch that
    /// names neither a scripted state nor a start with no request is refused. `scripts/check-ui-tests-offline.sh`
    /// keeps the tests from launching any other way.
    @MainActor
    func launchOffline(file: StaticString = #filePath, line: UInt = #line) {
        let isOffline = launchArguments.contains("-home-state") || launchArguments.contains("-live-start")
        guard isOffline, !launchArguments.contains("live") else {
            XCTFail("This launch would use the network: \(launchArguments)", file: file, line: line)
            return
        }
        launch()
    }
}

extension XCTestCase {
    /// Keeps a capture of the screen. It waits a moment first, for a figure or a fade that is still changing: `atOnce`
    /// is for what goes away by itself.
    @MainActor
    func keepScreenshot(named name: String, atOnce: Bool = false) {
        if !atOnce { usleep(400_000) }
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
