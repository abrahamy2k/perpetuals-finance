import SwiftUI
import UIKit

/// The finger that reads a chart. It starts when the finger rests, or moves more across than down, so the page still
/// scrolls from the chart, and it goes before the system's swipe back.
struct ChartScrub: UIGestureRecognizerRepresentable {
    let moved: (CGFloat) -> Void
    let ended: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> ReadingRecognizer {
        let reading = ReadingRecognizer()
        reading.delegate = context.coordinator
        return reading
    }

    func handleUIGestureRecognizerAction(_ recognizer: ReadingRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: moved(context.converter.localLocation.x)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

/// One finger that rests 180 ms or moves 4 pt sideways. A quicker touch is a tap, and one that moves down is a scroll.
final class ReadingRecognizer: UIGestureRecognizer {
    private static let press = Duration.milliseconds(180)
    private static let slop: CGFloat = 4

    private var start = CGPoint.zero
    private var resting: Task<Void, Never>?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard numberOfTouches == 1 else {
            state = state == .possible ? .failed : .cancelled
            return
        }
        start = location(in: view)
        resting = Task { [weak self] in
            try? await Task.sleep(for: Self.press)
            guard !Task.isCancelled, let self, state == .possible else { return }
            state = .began
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard state == .possible else {
            state = .changed
            return
        }
        let place = location(in: view)
        let across = abs(place.x - start.x)
        let down = abs(place.y - start.y)
        guard max(across, down) >= Self.slop else { return }
        state = across > down ? .began : .failed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        state = state == .possible ? .failed : .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .cancelled }

    override func reset() {
        super.reset()
        resting?.cancel()
        resting = nil
    }
}
