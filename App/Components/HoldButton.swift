import DesignSystem
import SwiftUI
import TradingCore

/// One tap on a screen. Two in the same place are two.
struct ScreenTap: Equatable {
    let place: CGPoint
    let time: TimeInterval
}

/// The write button of an order that opens in Danger. The finger holds it while it fills, and letting go cancels. A
/// tap or VoiceOver takes two steps instead: the first asks, the second sends, and it is heard only once the same
/// pause has passed. The rule is `HoldToSend`. When the order changes under it, the button goes back to rest.
struct HoldButton<Order: Equatable>: View {
    let label: String
    let confirmLabel: String
    /// What it would send.
    let order: Order
    /// Where a finger tapped on the screen last: one that is not on the button drops its question.
    var tapped: ScreenTap?
    /// It is being held, or its question waits for an answer: the figures stand still meanwhile.
    let onPressing: (Bool) -> Void
    let send: () -> Void

    @State private var state = HoldToSend.rest
    @State private var size = CGSize.zero
    @State private var frame = CGRect.zero
    /// When the finger that is down landed; the system clears it when it takes the touch away.
    @GestureState private var finger: TimeInterval?
    /// A finger that slid off and came back has let go: it must land again.
    @State private var hasLanded = false
    @State private var isListening = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private var isHolding: Bool {
        if case .holding = state { return true }
        return false
    }

    private var isAsking: Bool {
        if case .asking = state { return true }
        return false
    }

    private var text: String {
        if isAsking { return confirmLabel }
        if state == .short { return "Hold until it fills" }
        return isHolding && reduceMotion ? "Keep holding" : label
    }

    var body: some View {
        face
            .gesture(press)
            .onChange(of: finger) { _, new in
                guard new == nil else { return }
                hasLanded = false
                // Ended without its own end: the system took the finger.
                if isHolding { handle(.lost) }
            }
            .onChange(of: order) { handle(.changed) }
            .onChange(of: tapped) { _, tap in
                if let tap, !frame.contains(tap.place) { handle(.dismissed) }
            }
            .onChange(of: isEnabled) { _, enabled in if !enabled { handle(.changed) } }
            .onChange(of: state.isPress) { _, pressing in onPressing(pressing) }
            .onDisappear { if state.isPress { onPressing(false) } }
            .task(id: state) { await wait() }
            .sensoryFeedback(.impact(weight: .light), trigger: isHolding) { _, holding in holding }
    }

    private var face: some View {
        words
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Spacing.s16)
            .padding(.vertical, typeSize.isAccessibilitySize ? Spacing.s8 : 0)
            .background { fill }
            .contentShape(Capsule())
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: {
                frame = $0
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { handle(.press(began: now, at: now)) }
    }

    /// The question is dimmed over the pause in which an answer is not heard.
    private var words: some View {
        Text(text)
            .textStyle(.brandButton)
            .foregroundStyle(isEnabled ? Color.textPrimary : Color.textMuted)
            .multilineTextAlignment(.center)
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            .minimumScaleFactor(0.7)
            .opacity(isAsking && !isListening ? 0.6 : 1)
            .animation(isListening ? .linear(duration: 0.14) : nil, value: isListening)
    }

    /// The button is teal ink that fills with the primary colour, for as long as it takes.
    private var fill: some View {
        Capsule().fill(Color.surfaceTintStrongOpaque)
            .overlay { if isEnabled { Capsule().fill(Color.fillPrimary.opacity(0.36)) } }
            .overlay(alignment: .leading) {
                Rectangle().fill(Color.fillPrimary)
                    .scaleEffect(x: isHolding && !reduceMotion ? 1 : 0, y: 1, anchor: .leading)
                    .animation(
                        isHolding ? .linear(duration: HoldToSend.hold) : .easeOut(duration: 0.2), value: isHolding)
            }
            .clipShape(Capsule())
    }

    private var press: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($finger) { _, began, _ in if began == nil { began = now } }
            .onChanged { value in
                if !hasLanded, !isAsking { handle(.down(at: now)) }
                hasLanded = true
                let reach = CGRect(origin: .zero, size: size).insetBy(dx: -HoldToSend.drift, dy: -HoldToSend.drift)
                if !reach.contains(value.location) { handle(.lost) }
            }
            .onEnded { value in
                if isAsking {
                    let began = finger ?? now
                    if CGRect(origin: .zero, size: size).contains(value.location) {
                        handle(.press(began: began, at: now))
                    }
                } else {
                    handle(.up(at: now))
                }
            }
    }

    private func handle(_ event: HoldToSend.Event) {
        guard isEnabled || event == .changed else { return }
        let asked = isAsking
        if state.handle(event) {
            send()
        }
        if isAsking && !asked {
            AccessibilityNotification.Announcement("This position opens in Danger. Press again to confirm.").post()
        } else if event != .hintOver, state == .short {
            AccessibilityNotification.Announcement("Not sent. Hold until it fills.").post()
        }
    }

    /// The phases that pass by themselves.
    private func wait() async {
        isListening = false
        switch state {
        case .holding(let since):
            try? await Task.sleep(for: .seconds(max(0, HoldToSend.hold - (now - since))))
            if !Task.isCancelled { handle(.filled(at: max(now, since + HoldToSend.hold))) }
        case .short:
            try? await Task.sleep(for: .seconds(HoldToSend.hint))
            if !Task.isCancelled { handle(.hintOver) }
        case .asking:
            try? await Task.sleep(for: .seconds(HoldToSend.hold))
            if !Task.isCancelled { isListening = true }
        case .rest:
            break
        }
    }
}
