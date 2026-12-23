import DesignSystem
import SwiftUI
import TradingCore

/// The distance reading of an open position, for its card.
struct PositionReading {
    let distanceText: String
    let liquidationText: String
    /// `at $0.2118`, under `to liquidation`.
    let priceText: String
    /// `Safe`, `Caution \u{00B7} under 5%`, `Danger`: the word on the card. VoiceOver reads `stateWord`.
    let shortState: String
    /// Where the entry sits on the meter.
    let entryFraction: Decimal
    let state: RiskState
    let reasonText: String?
    let meter: MeterPosition

    init(snapshot: PositionSnapshot) {
        distanceText = NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation)
        liquidationText =
            "Liquidation at "
            + NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: snapshot.position.direction)
        let position = snapshot.position
        priceText = "at " + NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: position.direction)
        shortState = snapshot.assessment.rowLabel ?? "Safe"
        let entryGap =
            snapshot.markPrice > 0 ? abs(position.entryPrice - snapshot.liquidationPrice) / snapshot.markPrice : 0
        entryFraction = MeterPosition(gap: entryGap).fraction
        state = snapshot.assessment.state
        // The threshold is said once: when the label already carries it, the distance reason is dropped.
        let labelSaysIt = snapshot.assessment.label?.contains("% to liquidation") ?? false
        reasonText =
            switch snapshot.assessment.reason {
            case nil: nil
            case .distanceUnder5?: labelSaysIt ? nil : "Under 5% from liquidation."
            case .distanceUnder2?: labelSaysIt ? nil : "Under 2% from liquidation."
            case .bufferUnder50?: "It has lost more than half of what it can lose before liquidation."
            case .bufferUnder20?: "It has lost more than 80% of what it can lose before liquidation."
            }
        meter = MeterPosition(gap: snapshot.risk.distanceToLiquidation)
        stateWord = snapshot.assessment.label ?? "Safe"
    }

    /// `Safe`, `Caution · under 5% to liquidation`, `Danger`.
    let stateWord: String
}

/// The display figure card of P2: distance at Distance/Display, the state, the meter and the liquidation price.
struct PositionDistanceCard: View {
    @Environment(\.dangerColor) private var dangerColor
    let reading: PositionReading

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s12) { figure }
                VStack(alignment: .leading, spacing: Spacing.s4) { figure }
            }
            MeterLine(fraction: reading.meter.fraction, state: reading.state, entry: reading.entryFraction)
                .frame(height: 20)
            HStack(spacing: Spacing.s4) {
                if reading.state == .danger {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(reading.shortState).textStyle(.wideCaption).accessibilityLabel(reading.stateWord)
            }
            .foregroundStyle(reading.state == .danger ? dangerColor : Color.textSecondaryStrong)
            if reading.state == .danger, let reason = reading.reasonText {
                Text(reason).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
            }
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("position.card")
    }

    @ViewBuilder private var figure: some View {
        DistanceFigure(text: reading.distanceText, state: reading.state, size: .display)
        VStack(alignment: .leading, spacing: 0) {
            Text("to liquidation")
            Text(reading.priceText).accessibilityLabel(reading.liquidationText)
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textSecondaryStrong)
    }
}
