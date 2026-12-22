import XCTest

extension XCUIElement {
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
