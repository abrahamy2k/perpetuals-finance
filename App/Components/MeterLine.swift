import DesignSystem
import SwiftUI
import TradingCore

/// How far the drawing of an opening has gone.
struct MeterOpening {
    let moment: OpenMoment
    var isDrawn = false
    var isLanded = false
    /// The threshold the marker is passing, as a share of the track.
    var lit: Double?

    /// The fill and the marker ride one curve, so the ticks and the haptics fall where the timeline says.
    var travel: Animation {
        let curve = OpenMoment.drawCurve
        return .timingCurve(curve.x1, curve.y1, curve.x2, curve.y2, duration: Double(moment.draw) / 1_000)
            .delay(Double(OpenMoment.delay) / 1_000)
    }
}

/// The meter: the liquidation line at the left, the 2% and 5% ticks, and the marker at the distance
/// (0 to 20% of the mark). The fill is the room left: grey, and only Danger takes colour and the taller line.
struct MeterLine: View {
    @Environment(\.dangerColor) private var dangerColor
    let fraction: Decimal
    let state: RiskState
    /// The reading before a change, drawn as a hollow 6 pt ring on the same track (Add margin preview).
    var before: (fraction: Decimal, state: RiskState)?
    /// Where an open position came in.
    var entry: Decimal?
    /// The position closed: there is no distance left, and only the scale stays.
    var isEmpty = false
    /// The position is opening now: the fill and the marker travel to the distance once.
    var opening: MeterOpening?

    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let mid = proxy.size.height / 2
            let x = opening?.isDrawn == false ? 2 : place(fraction, in: width, least: 2)
            ZStack(alignment: .topLeading) {
                scale(width: width, mid: mid)
                fill(x: x, mid: mid).opacity(isEmpty ? 0 : 1)
                Rectangle()
                    .fill(state == .danger ? dangerColor : Color.textPrimary)
                    .frame(width: 2, height: state == .danger ? 16 : 12)
                    .offset(y: mid - (state == .danger ? 8 : 6))
                if let entry {
                    Rectangle().fill(Color.textSecondary)
                        .frame(width: 1, height: 12)
                        .offset(x: place(entry, in: width, least: 2) - 0.5, y: mid - 6)
                        .opacity(opening?.isLanded == false || isEmpty ? 0 : 1)
                }
                if let before {
                    Circle()
                        .stroke(Self.color(before.state, danger: dangerColor), lineWidth: 1.5)
                        .frame(width: 6, height: 6)
                        .offset(x: place(before.fraction, in: width, least: 3) - 3, y: mid - 3)
                }
                Circle()
                    .fill(Color.textPrimary)
                    .frame(width: 6, height: 6)
                    .offset(x: x - 3, y: mid - 3)
                    .animation(dotAnimation, value: x)
                    .opacity(isEmpty ? 0 : 1)
            }
        }
        // The dot's animation covers its whole position, not only `x`: when the line above the meter goes at the same
        // moment, the dot travelled to the new height by itself. Grouped, the meter moves as one and only `x` animates.
        .geometryGroup()
        .accessibilityHidden(true)
    }

    private var dotAnimation: Animation? {
        if let opening { return opening.travel }
        return reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1)
    }

    private func place(_ fraction: Decimal, in width: CGFloat, least: CGFloat) -> CGFloat {
        max(least, width * CGFloat(NSDecimalNumber(decimal: fraction).doubleValue))
    }

    /// The track and its two thresholds. They never move; a threshold answers when the marker of an opening passes it.
    @ViewBuilder private func scale(width: CGFloat, mid: CGFloat) -> some View {
        Rectangle().fill(Color.riskTrack).frame(width: width, height: 1).offset(y: mid - 0.5)
        ForEach([0.1, 0.25], id: \.self) { (tick: Double) in
            let isLit = opening?.lit == tick
            Rectangle().fill(isLit ? Color.textPrimary : Color.riskTick)
                .frame(width: 1, height: isLit ? 10 : 6)
                .offset(x: width * CGFloat(tick), y: mid - (isLit ? 5 : 3))
        }
    }

    @ViewBuilder private func fill(x: CGFloat, mid: CGFloat) -> some View {
        let height: CGFloat = state == .safe ? 1 : 2
        let bar = Rectangle()
            .fill(state == .danger ? dangerColor : Color.riskTick)
            .frame(width: x, height: height)
            .offset(y: mid - height / 2)
        if let opening { bar.animation(opening.travel, value: x) } else { bar }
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
