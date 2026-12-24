import DesignSystem
import SwiftUI
import TradingCore

/// The distance reading of an open position, for its card.
struct PositionReading {
    let distanceText: String
    let liquidationText: String
    /// `at $0.2118`, under `to liquidation`.
    let priceText: String
    /// `SOL down 4.80% in 24h`, `Caution \u{00B7} under 5%`, `Danger`: the line on the card. With no warning it is
    /// the day's move when the caller has one, otherwise `No warning`. VoiceOver reads `stateWord`.
    let shortState: String
    /// Where the entry sits on the meter.
    let entryFraction: Decimal
    let state: RiskState
    let reasonText: String?
    let meter: MeterPosition

    init(snapshot: PositionSnapshot, dayMove: String? = nil) {
        distanceText = NumberFormat.distance(
            snapshot.risk.distanceToLiquidation, liquidation: snapshot.liquidationPrice)
        liquidationText =
            NumberFormat.liquidationSentence(snapshot.liquidationPrice, direction: snapshot.position.direction)
        let position = snapshot.position
        priceText = NumberFormat.liquidationAt(snapshot.liquidationPrice, direction: position.direction)
        shortState = snapshot.assessment.rowLabel ?? dayMove ?? TicketCopy.noWarning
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
        stateWord = snapshot.assessment.label ?? dayMove ?? TicketCopy.noWarning
    }

    /// The position an order has just opened: its entry is the price of now.
    init(preview: OrderPreview, dayMove: String? = nil) {
        distanceText = NumberFormat.distance(
            preview.distanceToLiquidation, liquidation: preview.liquidationPrice)
        liquidationText = NumberFormat.liquidationSentence(
            preview.liquidationPrice, direction: preview.direction)
        priceText = NumberFormat.liquidationAt(preview.liquidationPrice, direction: preview.direction)
        shortState = preview.assessment.rowLabel ?? dayMove ?? TicketCopy.noWarning
        meter = MeterPosition(gap: preview.distanceToLiquidation)
        entryFraction = meter.fraction
        state = preview.assessment.state
        reasonText = nil
        stateWord = preview.assessment.label ?? dayMove ?? TicketCopy.noWarning
    }

    /// The position a leverage would open.
    init(leverage: LeverageReading, dayMove: String? = nil) {
        distanceText = leverage.distanceText
        liquidationText = leverage.liquidationText
        priceText = NumberFormat.liquidationAt(leverage.liquidationPrice, direction: leverage.direction)
        shortState = leverage.assessment.rowLabel ?? dayMove ?? TicketCopy.noWarning
        meter = leverage.meter
        entryFraction = meter.fraction
        state = leverage.state
        reasonText = nil
        stateWord = leverage.assessment.label ?? dayMove ?? TicketCopy.noWarning
    }

    /// `SOL down 4.80% in 24h` or `No warning`, `Caution · under 5% to liquidation`, `Danger`.
    let stateWord: String
}

/// The distance of a position on a glass card.
struct PositionDistanceCard: View {
    let reading: PositionReading

    var body: some View {
        DistanceReading(reading: reading)
            .padding(Spacing.s16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("position.card")
    }
}

/// The figure in its state's width, what it is and the price it is measured to, the meter and the state. The detail
/// of a position holds it on a card, and the result of an order shows it first, drawn once.
struct DistanceReading: View {
    @Environment(\.dangerColor) private var dangerColor
    let reading: PositionReading
    var size = DistanceFigure.Size.display
    /// The position before a change, as a hollow marker (Add margin).
    var before: PositionReading?
    var showsState = true
    /// The digits roll to a figure the person has asked for.
    var rolls = false
    var birth: MeterBirth?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s12) { figure }
                VStack(alignment: .leading, spacing: Spacing.s4) { figure }
            }
            MeterLine(
                fraction: reading.meter.fraction, state: reading.state,
                before: before.map { ($0.meter.fraction, $0.state) },
                entry: size == .display ? reading.entryFraction : nil, birth: birth
            )
            .frame(height: 20)
            if showsState { stateLine.follows(birth) }
        }
    }

    private var stateLine: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            DistanceState(reading: reading)
            if size == .display, reading.state == .danger, let reason = reading.reasonText {
                Text(reason).textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
            }
        }
    }

    @ViewBuilder private var figure: some View {
        // Shown once, final, when the marker rests: it never counts up.
        DistanceFigure(text: reading.distanceText, state: reading.state, size: size, rolls: rolls)
            .opacity(birth?.hasLanded == false ? 0 : 1)
            .animation(
                .timingCurve(0.165, 0.84, 0.44, 1, duration: Double(OpenTimeline.figureFade) / 1_000),
                value: birth?.hasLanded)
        VStack(alignment: .leading, spacing: 0) {
            Text("to liquidation")
            Text(reading.priceText).accessibilityLabel(reading.liquidationText)
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textSecondaryStrong)
    }
}

/// The state in words: grey, except Danger with its triangle and colour.
struct DistanceState: View {
    @Environment(\.dangerColor) private var dangerColor
    let reading: PositionReading

    var body: some View {
        HStack(spacing: Spacing.s4) {
            if reading.state == .danger { TablerIcon(name: "alert-triangle", size: 12) }
            Text(reading.shortState).textStyle(.wideCaption).accessibilityLabel(reading.stateWord)
        }
        .foregroundStyle(reading.state == .danger ? dangerColor : Color.textSecondaryStrong)
    }
}

/// The reading in a sheet, on an opaque raised card.
struct DistanceSheetCard: View {
    let reading: PositionReading
    var before: PositionReading?
    var showsState = true
    var rolls = false

    var body: some View {
        DistanceReading(reading: reading, size: .sheet, before: before, showsState: showsState, rolls: rolls)
            .padding(Spacing.s16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

extension View {
    /// What comes in just after the figure of a position that has opened.
    func follows(_ birth: MeterBirth?) -> some View {
        opacity(birth?.isFollowed == false ? 0 : 1)
            .animation(.easeOut(duration: Double(OpenTimeline.followFade) / 1_000), value: birth?.isFollowed)
    }
}
