import DesignSystem
import SwiftUI
import TradingCore

// MARK: - Ruler

/// One bar per 1X.
private let rulerStep = CGFloat(RulerMotion.step)

/// The lens: cos² falloff over 2.6 steps from the needle.
private func rulerFalloff(_ dx: CGFloat) -> CGFloat {
    let reach = 2.6 * rulerStep
    guard dx < reach else { return 0 }
    let c = cos(dx / reach * .pi / 2)
    return c * c
}

/// How much a bar is a neighbour of the needle: full at exactly one step, none at half or one and a half.
private func rulerNeighbour(_ dx: CGFloat) -> CGFloat {
    max(0, 1 - abs(dx - rulerStep) / (rulerStep / 2))
}

/// One bar per 1X, 36 pt apart, under a fixed teal needle. It follows the finger, keeps its momentum and snaps to whole
/// steps (`RulerMotion`). The edge fade is static; the neighbour ticks take the accent.
struct LeverageRuler: View {
    @Binding var leverage: Int
    let maximum: Int
    let reading: LeverageReading
    /// The rules of the market, for where its states change.
    let rules: TradingRules

    @State private var motion: RulerMotion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayPreferences) private var preferences

    init(leverage: Binding<Int>, maximum: Int, reading: LeverageReading, rules: TradingRules) {
        _leverage = leverage
        self.maximum = maximum
        self.reading = reading
        self.rules = rules
        _motion = State(initialValue: RulerMotion(leverage: leverage.wrappedValue, maximum: maximum))
    }

    var body: some View {
        TimelineView(.animation(paused: !motion.isMoving)) { timeline in
            GeometryReader { proxy in bars(width: proxy.size.width) }
                .onChange(of: timeline.date) { before, now in
                    motion.advance(by: now.timeIntervalSince(before))
                    choose()
                }
        }
        .mask { edgeFade }
        // The needle and the bars stand on one line, 8 pt above the ruler's bottom.
        .overlay(alignment: .bottom) { needle.padding(.bottom, RulerBar.floor) }
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 2)
                .onChanged { drag in
                    motion.drag(points: drag.translation.width)
                    choose()
                }
                .onEnded { motion.release(pointsPerSecond: $0.velocity.width) }
        )
        .onChange(of: leverage) { _, new in
            // A chip or VoiceOver chose it: the ruler goes there.
            if new != motion.leverage || !motion.isChoosing { motion.go(to: new, animated: !reduceMotion) }
        }
        .sensoryFeedback(trigger: leverage) { old, new in
            haptic(from: old, to: new)
        }
        .accessibilityElement()
        .accessibilityLabel("Leverage")
        .accessibilityValue(reading.accessibilityValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: leverage = min(leverage + 1, maximum)
            case .decrement: leverage = max(leverage - 1, 1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("leverage.ruler")
    }

    /// Only the bars in view, each at its distance from the needle.
    private func bars(width: CGFloat) -> some View {
        let reach = Int((width / 2 / rulerStep).rounded(.up)) + 1
        let centre = Int(motion.position.rounded())
        let first = max(centre - reach, 1)
        let last = max(min(centre + reach, maximum), first)
        return ZStack {
            ForEach(first...last, id: \.self) { value in
                let dx = (CGFloat(value) - CGFloat(motion.position)) * rulerStep
                RulerBar(value: value, isLast: value == maximum, lens: !reduceMotion, dx: abs(dx))
                    .frame(width: rulerStep)
                    .offset(x: dx)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The bars are where the finger is: the sheet's own animations never carry them.
        .transaction { $0.animation = nil }
    }

    private func choose() {
        if motion.isChoosing, motion.leverage != leverage { leverage = motion.leverage }
    }

    private var needle: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(preferences.increaseContrast ? Color.brandAccentSoft : Color.brandAccent)
            .overlay {
                if !preferences.reduceTransparency {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.brandAccentSoft, lineWidth: 1)
                }
            }
            .frame(width: 8, height: 84)
            .shadow(color: Color.black.opacity(0.35), radius: 4, y: 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var edgeFade: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0), location: 0.02),
                .init(color: .black.opacity(0.18), location: 0.16),
                .init(color: .black.opacity(0.6), location: 0.30),
                .init(color: .black, location: 0.42),
                .init(color: .black, location: 0.58),
                .init(color: .black.opacity(0.6), location: 0.70),
                .init(color: .black.opacity(0.18), location: 0.84),
                .init(color: .black.opacity(0), location: 0.98),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    /// `.selection` per detent; `.impact(.light)` at 1X and at the maximum; `.decrease` entering
    /// Caution or Danger and `.increase` leaving, each in place of that detent's selection.
    private func haptic(from old: Int, to new: Int) -> SensoryFeedback? {
        func state(_ value: Int) -> RiskState {
            RiskRule.standard.assess(
                RiskReading(distanceToLiquidation: rules.moveToLiquidation(leverage: value), bufferLeft: 1)
            ).state
        }
        let before = state(old)
        let after = state(new)
        if after > before { return .decrease }
        if after < before { return .increase }
        if new == 1 || new == maximum { return .impact(weight: .light) }
        return .selection
    }
}

/// A bar and its number. The bars stand on one line and grow upward near the needle (lens), each with its number
/// on top; the number under the needle clears and the two neighbours take the accent.
private struct RulerBar: View {
    static let floor: CGFloat = 8
    private static let rest: CGFloat = 44
    /// What the lens adds: 78 pt under the needle, 67 one step away, 48 two steps away.
    private static let lift: CGFloat = 34

    let value: Int
    let isLast: Bool
    let lens: Bool
    /// Distance from the needle in points.
    let dx: CGFloat

    var body: some View {
        let neighbour = rulerNeighbour(dx)
        let grow = lens ? rulerFalloff(dx) : 0
        let clear = min(max((dx - 0.35 * rulerStep) / (0.55 * rulerStep), 0), 1)
        let near = min(dx / (rulerStep / 2), 1)
        VStack(spacing: Spacing.s4) {
            Text("\(value)")
                .textStyle(.numericSmall)
                .foregroundStyle(Color.textPrimary)
                .fixedSize()
                .opacity(clear * min(0.64 + 2.9 * grow, 1))
                .scaleEffect(1 + 0.22 * grow, anchor: .bottom)
                .frame(height: 16)
                .offset(y: -Self.lift * grow)
            ZStack {
                Capsule().fill(Color.white).opacity(near * (0.64 + 0.64 * grow) * (1 - neighbour))
                Capsule().fill(Color.brandAccent).opacity(neighbour)
            }
            .frame(width: 2, height: Self.rest)
            .scaleEffect(x: 1, y: 1 + Self.lift / Self.rest * grow, anchor: .bottom)
            .overlay(alignment: .bottom) {
                // The end of the range, half a step past the maximum.
                if isLast {
                    Capsule().fill(Color.borderStrong).frame(width: 2, height: 24).offset(x: rulerStep / 2)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, Self.floor)
        .accessibilityHidden(true)
    }
}
