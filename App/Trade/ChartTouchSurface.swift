import SwiftUI
import UIKit

/// The part of a chart that takes the finger. Sideways it reads the chart; up and down the page still scrolls; a press
/// that rests reads too; a tap shows its point for a moment, or until a tap outside. System recognisers, because they
/// say in which direction a drag may begin.
struct ChartTouchSurface: UIViewRepresentable {
    /// Where the finger is, from 0 at the left edge to 1 at the right one.
    let move: (Double) -> Void
    let tap: (Double) -> Void
    let end: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(surface: self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let coordinator = context.coordinator
        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.follow(_:)))
        pan.maximumNumberOfTouches = 1
        let press = UILongPressGestureRecognizer(target: coordinator, action: #selector(Coordinator.follow(_:)))
        press.minimumPressDuration = 0.18
        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.tapped(_:)))
        let recognizers: [UIGestureRecognizer] = [pan, press, tap]
        for recognizer in recognizers {
            recognizer.delegate = coordinator
            view.addGestureRecognizer(recognizer)
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.surface = self
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.stopWatching()
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var surface: ChartTouchSurface
        private weak var view: UIView?
        private var outside: UITapGestureRecognizer?

        init(surface: ChartTouchSurface) {
            self.surface = surface
        }

        @objc func follow(_ recognizer: UIGestureRecognizer) {
            switch recognizer.state {
            case .began, .changed: surface.move(fraction(recognizer))
            case .ended, .cancelled, .failed: surface.end()
            default: break
            }
        }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            surface.tap(fraction(recognizer))
            watchOutside(recognizer.view)
        }

        @objc func tappedOutside(_ recognizer: UITapGestureRecognizer) {
            guard let view, !view.bounds.contains(recognizer.location(in: view)) else { return }
            surface.end()
            stopWatching()
        }

        /// A drag that starts sideways is for the chart; any other is the page's.
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        /// The tap outside never takes a tap from what is under it.
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            recognizer === outside
        }

        /// The page's drag and the system's swipe back wait for the chart to say the drag is not sideways. The swipe
        /// from the screen's edge does not wait.
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            recognizer is UIPanGestureRecognizer && other is UIPanGestureRecognizer
                && !(other is UIScreenEdgePanGestureRecognizer)
        }

        func stopWatching() {
            guard let outside else { return }
            outside.view?.removeGestureRecognizer(outside)
            self.outside = nil
        }

        private func watchOutside(_ view: UIView?) {
            guard outside == nil, let view, let window = view.window else { return }
            self.view = view
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(tappedOutside(_:)))
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = self
            window.addGestureRecognizer(recognizer)
            outside = recognizer
        }

        private func fraction(_ recognizer: UIGestureRecognizer) -> Double {
            guard let view = recognizer.view, view.bounds.width > 0 else { return 0 }
            return Double(recognizer.location(in: view).x / view.bounds.width)
        }
    }
}
