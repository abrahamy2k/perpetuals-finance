import DesignSystem
import SwiftUI
import TradingCore

/// The Leverage sheet (design-system.md §14.4 and §14.5, motion.md §12 rev 5.5).
/// One fitted height in every state: 588 pt with the ruler, 520 with the AX stepper.
/// The reading card is the only warning: no notice under the chips.
struct LeverageSheet: View {
    @Bindable var model: TicketModel
    let done: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var usesStepper: Bool { typeSize.isAccessibilitySize }

    private var detent: PresentationDetent {
        if typeSize >= .accessibility5 { return .large }
        return .height(usesStepper ? 520 : 588)
    }

    var body: some View {
        let reading = model.reading
        VStack(spacing: 0) {
            SheetHeader(title: "Leverage", close: done)
                .frame(height: 64)
            ScrollView {
                VStack(spacing: Spacing.s16) {
                    ReadingCard(reading: reading)
                    Text("\(reading.leverage)X")
                        .textStyle(.wideLeverage)
                        .foregroundStyle(Color.textPrimary)
                        .contentTransition(.numericText(value: Double(reading.leverage)))
                        .clipped()
                        .accessibilityHidden(true)
                    Text(reading.sizeText)
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondaryStrong)
                        .padding(.top, -Spacing.s12)
                        .transaction { $0.animation = nil }
                    if usesStepper {
                        LeverageStepper(leverage: $model.leverage, maximum: reading.maximum)
                    } else {
                        LeverageRuler(leverage: $model.leverage, maximum: reading.maximum, reading: reading)
                            .frame(height: 132)
                    }
                    LeverageChips(leverage: $model.leverage, maximum: reading.maximum)
                }
                .padding(.top, Spacing.s8)
                .padding(.bottom, Spacing.s16)
            }
            .scrollDisabled(!usesStepper)
            .scrollBounceBehavior(.basedOnSize)
            Button("Done", action: done)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, Spacing.s8)
                .padding(.bottom, Spacing.s24)
                .accessibilityIdentifier("leverage.done")
        }
        .padding(.horizontal, Spacing.s16)
        .animation(.spring(response: 0.35, dampingFraction: 1), value: reading.leverage)
        .presentationDetents([detent])
        .presentationBackground(Color.bgSheet)
        .presentationCornerRadius(Radius.sheet)
        .accessibilityIdentifier("leverage.sheet")
    }
}

// MARK: - Reading card

/// The live reading on an opaque card: state word, distance figure, meter, liquidation price and
/// the reason line in a slot that is always reserved, so the card never changes height.
private struct ReadingCard: View {
    let reading: LeverageReading

    @Environment(\.dynamicTypeSize) private var typeSize

    private var figureStyle: TextStyleToken {
        switch reading.state {
        case .safe: .distanceFullSafe
        case .caution: .distanceFullCaution
        case .danger: .distanceFullDanger
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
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
            VStack(alignment: .leading, spacing: Spacing.s8) {
                Text(reading.liquidationText)
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textPrimary)
                Text(reading.reasonText ?? " ")
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondaryStrong)
                    .id(reading.state)
                    .transition(.opacity)
                    .accessibilityHidden(reading.reasonText == nil)
            }
            .transaction { $0.animation = nil }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.vertical, Spacing.s16)
        .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? nil : 132, alignment: .top)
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
        .foregroundStyle(reading.state == .danger ? Color.riskDanger : Color.textPrimary)
        .id(reading.state)
        .transition(.opacity)
    }

    private var figure: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            Text(reading.distanceText)
                .textStyle(figureStyle)
                .foregroundStyle(Color.textPrimary)
                .transaction { $0.animation = nil }
            Text("to liquidation")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
        }
    }
}

/// The meter: the liquidation line at the left, the 2% and 5% ticks, and the marker at the distance
/// (0 to 20% of the mark). Only Danger takes colour and the taller line; Caution fills grey.
private struct DistanceMeter: View {
    let reading: LeverageReading

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let mid = proxy.size.height / 2
            let fraction = CGFloat(NSDecimalNumber(decimal: reading.meter.fraction).doubleValue)
            let x = max(2, width * fraction)
            let danger = reading.state == .danger
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.riskTrack).frame(width: width, height: 1).offset(y: mid - 0.5)
                ForEach([0.1, 0.25], id: \.self) { tick in
                    Rectangle().fill(Color.riskTick).frame(width: 1, height: 6)
                        .offset(x: width * tick, y: mid - 3)
                }
                if reading.state != .safe {
                    Rectangle()
                        .fill(danger ? Color.riskDanger : Color.riskTick)
                        .frame(width: x, height: 2)
                        .offset(y: mid - 1)
                }
                Rectangle()
                    .fill(danger ? Color.riskDanger : Color.textPrimary)
                    .frame(width: 2, height: danger ? 16 : 12)
                    .offset(y: mid - (danger ? 8 : 6))
                Circle()
                    .fill(Color.textPrimary)
                    .frame(width: 6, height: 6)
                    .offset(x: x - 3, y: mid - 3)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1), value: x)
            }
        }
        .accessibilityHidden(true)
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
