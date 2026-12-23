import DesignSystem
import SwiftUI
import TradingCore

/// The distance of a position, open or as an order or an edit would leave it.
struct PositionReading {
    private(set) var figure: String
    /// `$0.2118`; nothing when it has no such price, as a long at 1X.
    private(set) var liquidation: String?
    private(set) var state: RiskState
    let stateLabel: String
    /// For VoiceOver, the state in full.
    let spokenState: String
    let sentence: String
    let meter: MeterPosition
    /// Where the position came in, on the same track.
    var entry: MeterPosition?
    /// Where it was before an edit.
    var before: (fraction: Decimal, state: RiskState)?

    init(snapshot: PositionSnapshot) {
        let position = snapshot.position
        self.init(
            distance: snapshot.risk.distanceToLiquidation, liquidation: snapshot.liquidationPrice,
            direction: position.direction, assessment: snapshot.assessment)
        let gap = abs(position.entryPrice - snapshot.liquidationPrice)
        entry = MeterPosition(gap: snapshot.markPrice > 0 ? gap / snapshot.markPrice : 0)
    }

    init(preview: OrderPreview) {
        self.init(
            distance: preview.distanceToLiquidation, liquidation: preview.liquidationPrice,
            direction: preview.direction, assessment: preview.assessment)
        entry = MeterPosition(gap: preview.distanceToLiquidation)
    }

    init(_ reading: LeverageReading) {
        self.init(
            distance: reading.distance, liquidation: reading.liquidationPrice, direction: reading.direction,
            assessment: reading.assessment)
    }

    /// The position now, or where an edit would leave it, with a hollow marker where it is.
    init(now: PositionSnapshot, after: PositionSnapshot?) {
        let shown = after ?? now
        let was = NumberFormat.distancePercent(
            now.risk.distanceToLiquidation, liquidation: now.liquidationPrice)
        self.init(
            distance: shown.risk.distanceToLiquidation, liquidation: shown.liquidationPrice,
            direction: now.position.direction, assessment: shown.assessment, was: after == nil ? nil : was)
        if after != nil {
            before = (MeterPosition(gap: now.risk.distanceToLiquidation).fraction, now.assessment.state)
        }
    }

    private init(
        distance: Decimal,
        liquidation price: Decimal,
        direction: Direction,
        assessment: RiskAssessment,
        was: String? = nil
    ) {
        figure = NumberFormat.distancePercent(distance, liquidation: price)
        liquidation = price > 0 ? NumberFormat.liquidationPrice(price, direction: direction) : nil
        state = assessment.state
        stateLabel = assessment.meterLabel
        spokenState = assessment.spokenState
        sentence = assessment.sentence(distance: distance, liquidation: price, direction: direction, before: was)
        meter = MeterPosition(gap: distance)
    }

    /// The most room this reading may take at any distance: the widest figure, and both lines beside it.
    var widest: PositionReading {
        var reading = self
        reading.figure = "88.8%"
        reading.state = .safe
        reading.liquidation = liquidation ?? "$0.00"
        return reading
    }
}

/// One reading of the distance, the same on every surface: the figure at its state's width; beside it what it is and
/// the price it is measured to; the meter; and the state. Where they do not fit side by side, the two lines go under
/// the figure. Position detail holds it in a card and the result of an order draws it: it is one object in both
/// places, so it can travel.
struct DistanceReadingView: View {
    let reading: PositionReading
    var size = DistanceFigure.Size.screen
    /// The card of the Leverage sheet has no state at Safe.
    var showsState = true
    var opening: MeterOpening?
    var glide: Animation?
    /// While a position opens the figure waits for the marker, and the state for the figure.
    var showsFigure = true
    var showsWords = true
    /// The position closed: its line is gone.
    var hasEnded = false

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            headline
            MeterLine(
                fraction: reading.meter.fraction, state: reading.state, before: reading.before,
                entry: reading.entry?.fraction, isEmpty: hasEnded, opening: opening,
                glide: glide
            )
            // A tap ends the draw where it is final: a new meter, already there.
            .id(opening == nil)
            .frame(height: 20)
            if showsState {
                StateLine(state: reading.state, text: reading.stateLabel)
                    .opacity(showsWords ? 1 : 0)
                    .id(reading.stateLabel)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var headline: some View {
        if typeSize.isAccessibilitySize {
            stacked
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s12) {
                    figure.lineLimit(1)
                    phrase.lineLimit(1)
                }
                stacked
            }
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 0) {
            figure.amountLine()
            phrase.amountLine()
        }
    }

    private var figure: some View {
        DistanceFigure(text: reading.figure, state: reading.state, size: size).opacity(showsFigure ? 1 : 0)
    }

    private var phrase: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("to liquidation")
            if let liquidation = reading.liquidation { Text("at \(liquidation)") }
        }
        .textStyle(.wideCaption)
        .foregroundStyle(Color.textSecondary)
    }
}

/// The state under a meter: the triangle and the heat colour only for Danger, grey otherwise.
struct StateLine: View {
    @Environment(\.dangerColor) private var dangerColor
    let state: RiskState
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if state == .danger {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(text).textStyle(.wideCaption)
        }
        .foregroundStyle(state == .danger ? dangerColor : Color.textSecondary)
    }
}

/// The reading in a sheet, on an opaque card: 132 pt with the state, 104 without it, and more where the two lines go
/// under the figure. VoiceOver hears it as one sentence.
struct DistanceCard: View {
    let reading: PositionReading
    var showsState = true

    var body: some View {
        DistanceReadingView(reading: reading, size: .sheet, showsState: showsState)
            .padding(Spacing.s16)
            .clipped()
            .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(reading.sentence)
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
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(reading.sentence)
            .accessibilityIdentifier("position.card")
    }
}
