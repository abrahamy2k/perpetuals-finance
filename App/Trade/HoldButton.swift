import DesignSystem
import SwiftUI
import TradingCore

/// The button that sends an order in Danger. It starts as glass and becomes the primary button as it fills under the
/// finger. What it decides is `HoldToSend`, in the core; this draws it and tells it what the finger does.
struct HoldButton: View {
    /// What it would send now, or none while nothing may be sent.
    let order: OrderPreview?
    let label: String
    let confirmLabel: String
    /// Raised by a press anywhere else on the sheet, which takes the question back.
    let dismissals: Int
    /// Told when a hold or a question begins and when it ends: the figures stand still meanwhile.
    let engaged: (Bool) -> Void
    let send: (HeldOrder) -> Void

    @State private var button = HoldToSend()
    @State private var fill: CGFloat = 0
    @State private var askingOpacity = 1.0
    @State private var size = CGSize.zero
    /// The finger is on it.
    @State private var isDown = false
    @State private var clock: Task<Void, Never>?
    /// Raised when a phase has had its time.
    @State private var due = 0
    /// Back to false by itself however the touch ends, also when the system takes it.
    @GestureState private var isTouched = false
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        Text(text)
            .textStyle(.brandButton)
            .foregroundStyle(order == nil ? Color.textSecondary : Color.textPrimary)
            .opacity(askingOpacity)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Spacing.s16)
            .background {
                glass
                Rectangle().fill(Color.fillPrimary)
                    .scaleEffect(x: max(fill, Self.drawn), y: 1, anchor: .leading)
                    .clipShape(Capsule())
            }
            .overlay(Capsule().stroke(Color.borderGlass, lineWidth: 0.5))
            .givesWay(isHolding || Self.drawn > 0)
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                size = $0
            }
            .gesture(touch)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { handle(.activated) }
            .accessibilityIdentifier("review.confirm")
            .disabled(order == nil)
            .onChange(of: isTouched) { _, touched in
                // After the end of the gesture, if it had one: a touch the system took has none.
                guard !touched else { return }
                Task {
                    guard isDown else { return }
                    isDown = false
                    handle(.lost)
                }
            }
            .onChange(of: scenePhase) { _, phase in
                // Out of sight, a hold ends and a question is taken back.
                if phase != .active { handle(isHolding ? .lost : .dismissed) }
            }
            .onChange(of: order) { _, _ in handle(.changed) }
            // After the order: a change in the same turn is heard first, and the order here is the one of now.
            .onChange(of: due) { _, _ in handle(.tick) }
            .onChange(of: dismissals) { _, _ in handle(.dismissed) }
            .onChange(of: button.phase) { _, phase in show(phase) }
            .onChange(of: isHolding || isAsking) { _, isOn in engaged(isOn) }
            .onDisappear {
                clock?.cancel()
                engaged(false)
            }
    }

    /// `-hold-drawn 60`, in a debug build only: the button as it looks 60% into a hold, for a capture. It is a drawing:
    /// nothing is held, and nothing can be sent by it.
    private static let drawn: CGFloat = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-hold-drawn"), arguments.indices.contains(index + 1),
            let percent = Double(arguments[index + 1])
        else { return 0 }
        return CGFloat(min(max(percent / 100, 0), 1))
        #else
        return 0
        #endif
    }()

    /// The colour of a primary button lies over the glass while it can be used; disabled, the glass alone.
    @ViewBuilder private var glass: some View {
        if order != nil, preferences.reduceTransparency {
            Capsule().fill(Color.fillHoldSolid)
        } else {
            Capsule().fill(Color.surfaceGlassStrong)
            if order != nil { Capsule().fill(Color.fillHold) }
        }
    }

    private var isHolding: Bool {
        if case .holding = button.phase { return true }
        return false
    }

    private var isAsking: Bool {
        if case .asking = button.phase { return true }
        return false
    }

    private var text: String {
        switch button.phase {
        case .rest: label
        case .holding: reduceMotion ? TicketCopy.keepHolding : label
        case .short: TicketCopy.holdHint
        case .asking: confirmLabel
        }
    }

    private var touch: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTouched) { _, touched, _ in touched = true }
            .onChanged { value in
                // The first change is the finger landing; the ones after it, where it goes.
                if !isDown {
                    isDown = true
                    // An answer counts from when the finger landed, also if the app was busy: one that began before the
                    // question was heard is not one.
                    handle(.pressed, late: isAsking ? Date().timeIntervalSince(value.time) : 0)
                }
                if !reach.contains(value.location) { handle(.lost) }
            }
            .onEnded { value in
                isDown = false
                handle(reach.contains(value.location) ? .released : .lost)
            }
    }

    /// The button and the drift it allows around it.
    private var reach: CGRect {
        CGRect(origin: .zero, size: size).insetBy(dx: -HoldToSend.drift, dy: -HoldToSend.drift)
    }

    private func handle(_ event: HoldToSend.Event, late: TimeInterval = 0) {
        let now = Int((ProcessInfo.processInfo.systemUptime - max(late, 0)) * 1_000)
        // A hold is a finger: its time counts only while there is one.
        if event == .tick, isHolding, !isDown { return }
        guard let held = button.handle(event, order: order, at: now) else { return }
        Haptics.firm()
        send(held)
    }

    /// Draws a phase, and wakes the button when its time is up.
    private func show(_ phase: HoldToSend.Phase) {
        clock?.cancel()
        askingOpacity = 1
        switch phase {
        case .holding:
            Haptics.light()
            if !reduceMotion {
                withAnimation(.linear(duration: Double(HoldToSend.hold) / 1_000)) { fill = 1 }
            }
            wake(after: HoldToSend.hold)
        case .short:
            empty()
            wake(after: HoldToSend.hint)
            AccessibilityNotification.Announcement("Not sent. \(TicketCopy.holdHint).").post()
        case .asking:
            empty()
            askingOpacity = 0.6
            // Full strength as it starts to listen.
            let last = 0.14
            withAnimation(.linear(duration: last).delay(Double(HoldToSend.hold) / 1_000 - last)) { askingOpacity = 1 }
            AccessibilityNotification.Announcement("This position opens in Danger. Press again to confirm.").post()
        case .rest:
            empty()
        }
    }

    private func empty() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { fill = 0 }
    }

    private func wake(after milliseconds: Int) {
        clock = Task {
            // A little late, so the pause has passed on the core's clock too.
            try? await Task.sleep(for: .milliseconds(milliseconds + 5))
            // If the app was busy until now, the finger may have lifted in time: that is heard before this counts.
            try? await Task.sleep(for: .milliseconds(20))
            if !Task.isCancelled { due += 1 }
        }
    }
}
