import DesignSystem
import SwiftUI
import TradingCore

/// How far the drawing of a new position's meter has gone (`OpenTimeline`): the fill and the marker travel from the
/// liquidation line, each threshold answers as it is passed, and the entry is set when the marker rests.
struct MeterBirth: Equatable {
    static let tick = Double(OpenTimeline.tick) / 1_000

    var isDrawn = false
    var passed: Set<OpenTimeline.Threshold> = []
    var hasLanded = false
    /// The rows under the reading.
    var isFollowed = false
    let duration: Double

    init(_ timeline: OpenTimeline) { duration = Double(timeline.draw) / 1_000 }

    var draw: Animation {
        let curve = OpenTimeline.drawCurve
        return .timingCurve(curve.x1, curve.y1, curve.x2, curve.y2, duration: duration)
    }
}

/// The meter: the liquidation line at the left, the 2% and 5% ticks, and the marker at the distance
/// (0 to 20% of the mark). Only Danger takes colour and the taller line; Caution fills grey.
struct MeterLine: View {
    @Environment(\.dangerColor) private var dangerColor
    let fraction: Decimal
    let state: RiskState
    /// The reading before a change, drawn as a hollow 10 pt ring on the same track (Add margin preview).
    var before: (fraction: Decimal, state: RiskState)?
    /// Where the entry sits on the same track; a thin tick.
    var entry: Decimal?
    /// The moment it is drawn for the first time, on the result of an order.
    var birth: MeterBirth?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let mid = proxy.size.height / 2
            let x = birth?.isDrawn == false ? 2 : Self.centre(fraction, width: width)
            let danger = state == .danger
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.riskTrack).frame(width: width, height: 1).offset(y: mid - 0.5)
                tick(at: 0.1, width: width, mid: mid, passed: birth?.passed.contains(.danger) == true)
                tick(at: 0.25, width: width, mid: mid, passed: birth?.passed.contains(.caution) == true)
                if let entry {
                    Rectangle().fill(Color.riskTick).frame(width: 1, height: 12)
                        .scaleEffect(x: 1, y: birth?.hasLanded == false ? 0 : 1)
                        .animation(.easeOut(duration: 0.12), value: birth?.hasLanded)
                        .offset(x: Self.centre(entry, width: width), y: mid - 6)
                }
                Rectangle()
                    .fill(danger ? dangerColor : Color.riskTick)
                    .frame(width: x, height: 2)
                    .offset(y: mid - 1)
                    .animation(motion, value: x)
                Rectangle()
                    .fill(danger ? dangerColor : Color.textPrimary)
                    .frame(width: 2, height: danger ? 16 : 12)
                    .offset(y: mid - (danger ? 8 : 6))
                if let before {
                    Circle()
                        .strokeBorder(Self.color(before.state, danger: dangerColor), lineWidth: 1.5)
                        .background(Circle().fill(Color.bgCanvas))
                        .frame(width: 10, height: 10)
                        .offset(x: Self.centre(before.fraction, width: width) - 5, y: mid - 5)
                }
                Circle()
                    .fill(Color.textPrimary)
                    .frame(width: 10, height: 10)
                    .background(Circle().fill(Color.bgCanvas).padding(-2))
                    .offset(x: x - 5, y: mid - 5)
                    .animation(motion, value: x)
            }
        }
        // The dot's animation covers its whole position, not only `x`: when the line above the meter goes at the same
        // moment, the dot travelled to the new height by itself. Grouped, the meter moves as one and only `x` animates.
        .geometryGroup()
        .accessibilityHidden(true)
    }

    private var motion: Animation? {
        if reduceMotion { return nil }
        return birth?.draw ?? .spring(response: 0.35, dampingFraction: 1)
    }

    /// A threshold: it stands up and lights for a moment as the marker passes it.
    private func tick(at share: CGFloat, width: CGFloat, mid: CGFloat, passed: Bool) -> some View {
        Rectangle().fill(Color.riskTick).frame(width: 1, height: 6)
            .keyframeAnimator(initialValue: 0.0, trigger: passed) { view, lift in
                view.overlay(Color.textPrimary.opacity(lift)).scaleEffect(x: 1, y: 1 + 0.67 * lift)
            } keyframes: { _ in
                LinearKeyframe(1, duration: 0.3 * MeterBirth.tick)
                LinearKeyframe(0, duration: 0.7 * MeterBirth.tick)
            }
            .offset(x: width * share, y: mid - 3)
    }

    /// The centre of a marker: the track starts after the 2 pt liquidation line.
    private static func centre(_ fraction: Decimal, width: CGFloat) -> CGFloat {
        2 + (width - 2) * min(CGFloat(NSDecimalNumber(decimal: fraction).doubleValue), 1)
    }

    /// The before ring's colour follows its state: Danger in risk colour, Caution grey, Safe white.
    static func color(_ state: RiskState, danger: Color) -> Color {
        switch state {
        case .danger: danger
        case .caution: .textSecondary
        case .safe: .textPrimary
        }
    }
}
