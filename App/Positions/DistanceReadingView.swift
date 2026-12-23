import DesignSystem
import SwiftUI
import TradingCore

/// The distance reading of a position, open or just opened.
struct PositionReading {
    let distanceText: String
    /// Nothing when the position has no such price, as a long at 1X.
    let liquidationText: String?
    let state: RiskState
    /// `Safe`, `Caution · under 5% to liquidation`, `Danger`.
    let stateWord: String
    let reasonText: String?
    let meter: MeterPosition
    /// Where the position came in, on the same track.
    let entry: MeterPosition

    init(snapshot: PositionSnapshot) {
        let position = snapshot.position
        let gap = abs(position.entryPrice - snapshot.liquidationPrice)
        self.init(
            distance: snapshot.risk.distanceToLiquidation, liquidation: snapshot.liquidationPrice,
            direction: position.direction, assessment: snapshot.assessment,
            entryGap: snapshot.markPrice > 0 ? gap / snapshot.markPrice : 0)
    }

    init(preview: OrderPreview) {
        self.init(
            distance: preview.distanceToLiquidation, liquidation: preview.liquidationPrice,
            direction: preview.direction, assessment: preview.assessment, entryGap: preview.distanceToLiquidation)
    }

    private init(
        distance: Decimal, liquidation: Decimal, direction: Direction, assessment: RiskAssessment, entryGap: Decimal
    ) {
        distanceText = NumberFormat.distancePercent(distance, liquidation: liquidation)
        liquidationText = NumberFormat.liquidationLine(liquidation, direction: direction)
        state = assessment.state
        stateWord = assessment.label ?? "Safe"
        // The threshold is said once: when the label already carries it, the distance reason is dropped.
        let labelSaysIt = assessment.label?.contains("% to liquidation") ?? false
        reasonText =
            switch assessment.reason {
            case nil: nil
            case .distanceUnder5?: labelSaysIt ? nil : "Under 5% from liquidation."
            case .distanceUnder2?: labelSaysIt ? nil : "Under 2% from liquidation."
            case .bufferUnder50?: "It has lost more than half of what it can lose before liquidation."
            case .bufferUnder20?: "It has lost more than 80% of what it can lose before liquidation."
            }
        meter = MeterPosition(gap: distance)
        entry = MeterPosition(gap: entryGap)
    }
}

/// The full reading: the figure at its state's width, the state, the meter and the liquidation price. Position detail
/// holds it in a card and the result of an order draws it. It is one object in both places, so it can travel.
struct DistanceReadingView: View {
    @Environment(\.dangerColor) private var dangerColor
    let reading: PositionReading
    var opening: MeterOpening?
    /// While a position opens the figure waits for the marker, and the words for the figure.
    var showsFigure = true
    var showsWords = true
    /// The position closed: its line is gone.
    var hasEnded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            DistanceLine(text: reading.distanceText, state: reading.state, size: .display, words: .wideLabel)
                .opacity(showsFigure ? 1 : 0)
            Group {
                HStack(spacing: Spacing.s8) {
                    if reading.state == .danger {
                        Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    }
                    Text(reading.stateWord).textStyle(.bodyStrong)
                }
                .foregroundStyle(reading.state == .danger ? dangerColor : Color.textSecondaryStrong)
                if let reason = reading.reasonText {
                    Text(reason).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
                }
            }
            .opacity(showsWords ? 1 : 0)
            MeterLine(
                fraction: reading.meter.fraction, state: reading.state, entry: reading.entry.fraction,
                isEmpty: hasEnded, opening: opening
            )
            // A tap ends the draw where it is final: a new meter, already there.
            .id(opening == nil)
            .frame(height: 12)
            if let liquidation = reading.liquidationText {
                Text(liquidation).textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The reading in Position detail's card.
struct PositionDistanceCard: View {
    let reading: PositionReading
    /// While the reading of an opening travels here, the card forms around the place it will take.
    var isHidden = false
    var hasEnded = false
    var reportFrame: (CGRect) -> Void = { _ in }

    var body: some View {
        DistanceReadingView(reading: reading, hasEnded: hasEnded)
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: {
                reportFrame($0)
            }
            .opacity(isHidden ? 0 : 1)
            .padding(Spacing.s16)
            .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("position.card")
    }
}
