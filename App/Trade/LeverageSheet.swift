import DesignSystem
import SwiftUI
import TradingCore

/// The Leverage sheet (design-system.md §14.6 and §14.5, motion.md §12 rev 5.6).
/// Bottom anchored: the sheet is 558 pt at Safe and 586 with a warning (AX stepper 494 and 522).
/// The card grows by 28 pt when the reason line arrives and the sheet grows upward by the same,
/// on the same 240 ms step, so the ruler, chips and Done never move.
struct LeverageSheet: View {
    @Bindable var model: TicketModel
    let done: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var usesStepper: Bool { typeSize.isAccessibilitySize }

    /// The measured content: 558 or 586 pt with the ruler (494 or 522 with the stepper) when the layout
    /// matches §14.6. Measuring keeps the sheet exactly on its content, with no band above or below.
    @State private var contentHeight: CGFloat = 558

    private var detent: PresentationDetent {
        typeSize >= .accessibility5 ? .large : .height(contentHeight)
    }

    var body: some View {
        let reading = model.reading
        let warning = reading.state != .safe
        VStack(spacing: 0) {
            SheetHeader(title: "Leverage", close: done)
                .padding(.top, Spacing.s16)
                .padding(.bottom, Spacing.s4)
            VStack(spacing: 0) {
                ReadingCard(reading: reading)
                    .padding(.top, Spacing.s8)
                VStack(spacing: 0) {
                    Text("\(reading.leverage)X")
                        .textStyle(.wideLeverage)
                        .foregroundStyle(Color.textPrimary)
                        .contentTransition(.numericText(value: Double(reading.leverage)))
                        .clipped()
                        .accessibilityHidden(true)
                    Text(reading.sizeText)
                        .accessibilityIdentifier("leverage.size")
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondaryStrong)
                        .transaction { $0.animation = nil }
                }
                .frame(minHeight: 64, alignment: .bottom)
                .padding(.top, Spacing.s16)
                if usesStepper {
                    LeverageStepper(leverage: $model.leverage, maximum: reading.maximum)
                        .padding(.top, Spacing.s8)
                } else {
                    LeverageRuler(leverage: $model.leverage, maximum: reading.maximum, reading: reading)
                        .frame(height: 132)
                        .padding(.top, Spacing.s4)
                }
                LeverageChips(leverage: $model.leverage, maximum: reading.maximum)
                    .padding(.top, Spacing.s16)
                    .padding(.bottom, Spacing.s16)
            }
            Button("Done", action: done)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, Spacing.s8)
                // Done's bottom sits 8 pt above the bottom safe area: 42 pt from the edge at 874 (Figma).
                .padding(.bottom, Spacing.s8)
                .accessibilityIdentifier("leverage.done")
        }
        .padding(.horizontal, Spacing.s16)
        .fixedSize(horizontal: false, vertical: typeSize < .accessibility5)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            contentHeight = ceil($0)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .animation(.spring(response: 0.35, dampingFraction: 1), value: reading.leverage)
        .animation(reduceMotion ? nil : .timingCurve(0.165, 0.84, 0.44, 1, duration: 0.24), value: warning)
        .presentationDetents([detent])
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
    }
}

// MARK: - Reading card

/// The live reading on an opaque card: state word, distance figure, meter and liquidation price,
/// 104 pt at Safe; the reason line adds 28 pt at Caution and Danger.
private struct ReadingCard: View {
    @Environment(\.dangerColor) private var dangerColor
    let reading: LeverageReading

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let warning = reading.reasonText != nil
        VStack(alignment: .leading, spacing: Spacing.s8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    stateLabel
                    Spacer(minLength: Spacing.s8)
                    figure
                }
                VStack(alignment: .leading, spacing: Spacing.s4) {
                    stateLabel
                    figure
                }
            }
            DistanceMeter(reading: reading)
                .frame(height: 12)
            Text(reading.liquidationText)
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textPrimary)
                .transaction { $0.animation = nil }
            if let reason = reading.reasonText {
                Text(reason)
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondaryStrong)
                    .id(reading.state)
                    .transition(.opacity)
            }
        }
        .padding(Spacing.s16)
        .frame(
            maxWidth: .infinity,
            minHeight: typeSize.isAccessibilitySize ? nil : (warning ? 132 : 104),
            maxHeight: typeSize.isAccessibilitySize ? nil : (warning ? 132 : 104),
            alignment: .top
        )
        .clipped()
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .animation(.timingCurve(0.165, 0.84, 0.44, 1, duration: 0.24), value: reading.state)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("leverage.card")
    }

    private var stateLabel: some View {
        HStack(spacing: Spacing.s8) {
            if reading.state == .danger {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(reading.stateWord).textStyle(.bodyStrong)
        }
        .foregroundStyle(reading.state == .danger ? dangerColor : Color.textPrimary)
        .id(reading.state)
        .transition(.opacity)
    }

    private var figure: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            DistanceFigure(text: reading.distanceText, state: reading.state)
            Text("to liquidation")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
        }
    }
}

/// The meter for a leverage reading.
struct DistanceMeter: View {
    let reading: LeverageReading

    var body: some View {
        MeterLine(fraction: reading.meter.fraction, state: reading.state)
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let mid = proxy.size.height / 2
            let x = Self.centre(fraction, width: width)
            let danger = state == .danger
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.riskTrack).frame(width: width, height: 1).offset(y: mid - 0.5)
                ForEach([0.1, 0.25], id: \.self) { tick in
                    Rectangle().fill(Color.riskTick).frame(width: 1, height: 6)
                        .offset(x: width * tick, y: mid - 3)
                }
                if let entry {
                    Rectangle().fill(Color.riskTick).frame(width: 1, height: 12)
                        .offset(x: Self.centre(entry, width: width), y: mid - 6)
                }
                Rectangle()
                    .fill(danger ? dangerColor : Color.riskTick)
                    .frame(width: x, height: 2)
                    .offset(y: mid - 1)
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
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1), value: x)
            }
        }
        // The dot's animation covers its whole position, not only `x`: when the line above the meter goes at the same
        // moment, the dot travelled to the new height by itself. Grouped, the meter moves as one and only `x` animates.
        .geometryGroup()
        .accessibilityHidden(true)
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

// MARK: - Stepper and chips

/// At accessibility sizes the ruler becomes a stepper: −, the range, + (56 pt buttons).
private struct LeverageStepper: View {
    @Binding var leverage: Int
    let maximum: Int

    var body: some View {
        HStack {
            button("minus", label: "Lower leverage", enabled: leverage > 1) { leverage -= 1 }
            Spacer(minLength: Spacing.s8)
            Text("1X to \(maximum)X")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
                .multilineTextAlignment(.center)
            Spacer(minLength: Spacing.s8)
            button("plus", label: "Raise leverage", enabled: leverage < maximum) { leverage += 1 }
        }
        .sensoryFeedback(.selection, trigger: leverage)
    }

    private func button(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Color.iconPrimary)
                .frame(width: 56, height: 56)
                .background(Color.fillSecondary, in: Circle())
                .overlay(Circle().stroke(Color.borderGlass, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

/// Min, 2X, 5X, 10X and Max. The selected chip is solid white with ink text.
private struct LeverageChips: View {
    @Binding var leverage: Int
    let maximum: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let chips = LeverageReading.chips(maximum: maximum)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.s8) { content(chips) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Spacing.s8)], spacing: Spacing.s8) {
                content(chips)
            }
        }
    }

    private func content(_ chips: [LeverageChip]) -> some View {
        ForEach(chips) { chip in
            let selected = chip.leverage == leverage
            Button {
                withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 1)) {
                    leverage = chip.leverage
                }
            } label: {
                Text(chip.title)
                    .textStyle(.labelChip)
                    .foregroundStyle(selected ? Color.bgCanvas : Color.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(selected ? Color.textPrimary : Color.surfaceTintStrongOpaque))
                    .overlay(Capsule().stroke(Color.borderGlass, lineWidth: selected ? 0 : 0.5))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("leverage.chip.\(chip.title)")
        }
    }
}
