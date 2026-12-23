import DesignSystem
import SwiftUI
import TradingCore

// MARK: - Ruler

/// One bar per 1X.
private let rulerStep: CGFloat = 36

/// Under the foot that the bars and the needle share.
private let rulerFloor: CGFloat = 8
private let barHeight: CGFloat = 44
/// How much taller a bar is under the needle.
private let barGrowth: CGFloat = 0.52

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

/// One bar per 1X, 36 pt apart. It follows the finger, keeps the system's momentum and snaps to
/// whole steps under a fixed teal needle. The edge fade is static; the neighbour ticks take the accent at 60%.
struct LeverageRuler: View {
    @Binding var leverage: Int
    let maximum: Int
    let reading: LeverageReading
    /// The state a leverage opens in, on this market and side.
    let state: (Int) -> RiskState

    @State private var position: Int?
    /// Where the needle is, in steps, while the ruler moves: 1 at 1X, fractional mid drag.
    @State private var needleAt: CGFloat?
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.displayPreferences) private var preferences

    var body: some View {
        GeometryReader { proxy in
            let lens = !reduceMotion
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(1...maximum, id: \.self) { value in
                        RulerBar(
                            value: value,
                            isLast: value == maximum,
                            lens: lens,
                            dx: abs(CGFloat(value) - (needleAt ?? CGFloat(leverage))) * rulerStep
                        )
                        .frame(width: rulerStep, height: 132)
                        .id(value)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $position, anchor: .center)
            .contentMargins(.horizontal, proxy.size.width / 2 - rulerStep / 2, for: .scrollContent)
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                (geometry.contentOffset.x + geometry.contentInsets.leading) / rulerStep + 1
            } action: { _, new in
                needleAt = min(max(new, 1), CGFloat(maximum))
            }
            .mask { edgeFade }
            // The needle stands on the bars' floor.
            .overlay(alignment: .bottom) { needle.padding(.bottom, rulerFloor) }
        }
        .onAppear { position = leverage }
        .onChange(of: position) { _, new in
            if let new, new != leverage { leverage = new }
        }
        .onChange(of: leverage) { _, new in
            if position != new {
                withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 1)) { position = new }
            }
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

    private var needle: some View {
        Capsule()
            .fill(preferences.increaseContrast ? Color.brandAccentSoft : Color.brandAccent)
            .overlay {
                if !preferences.reduceTransparency {
                    Capsule().stroke(Color.brandAccentSoft.opacity(0.35), lineWidth: 1)
                }
            }
            .frame(width: 8, height: 84)
            .shadow(color: Color.black.opacity(0.35), radius: 6, y: 2)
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
        let before = state(old)
        let after = state(new)
        if after > before { return .decrease }
        if after < before { return .increase }
        if new == 1 || new == maximum { return .impact(weight: .light) }
        return .selection
    }
}

/// A bar and its number. Near the needle the bar grows (lens), the number under the needle clears,
/// and the two neighbours take the accent at 60%. All by transform, opacity and colour.
private struct RulerBar: View {
    let value: Int
    let isLast: Bool
    let lens: Bool
    /// Distance from the needle in points.
    let dx: CGFloat

    var body: some View {
        let neighbour = rulerNeighbour(dx)
        let grow = lens ? rulerFalloff(dx) : 0
        // Bars stand on one floor and grow upward near the needle. Each number stays 4 pt over its bar.
        VStack(spacing: Spacing.s4) {
            Spacer(minLength: 0)
            Text("\(value)")
                .textStyle(.numericSmall)
                .foregroundStyle(Color.textPrimary)
                .opacity(min(max((dx - 0.35 * rulerStep) / (0.55 * rulerStep), 0), 1))
                .scaleEffect(1 + 0.08 * grow, anchor: .bottom)
                .frame(height: 16)
                .offset(y: -barHeight * barGrowth * grow)
            ZStack {
                Capsule().fill(Color.white).opacity(0.64 * (1 - neighbour))
                Capsule().fill(Color.brandAccent).opacity(0.6 * neighbour)
            }
            .frame(width: 2, height: barHeight)
            .scaleEffect(x: 1, y: 1 + barGrowth * grow, anchor: .bottom)
            .overlay(alignment: .bottomTrailing) {
                if isLast {
                    Capsule()
                        .stroke(Color.borderStrong, lineWidth: 1)
                        .frame(width: 6, height: barHeight)
                        .offset(x: rulerStep * 0.75 + 2)
                }
            }
        }
        .padding(.bottom, rulerFloor)
        .accessibilityHidden(true)
    }
}
