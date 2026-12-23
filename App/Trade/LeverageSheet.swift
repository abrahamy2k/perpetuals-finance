import DesignSystem
import SwiftUI
import TradingCore

/// The Leverage sheet: the distance card, the ruler and its chips, then Done.
/// The sheet has one height for every state. At Safe the card leaves 28 pt over it, and grows up into them when the
/// state line arrives, on the 240 ms step. The system moves a sheet to a new height in one frame, so nothing
/// here asks for one: the sheet, the ruler, the chips and Done never move.
struct LeverageSheet: View {
    @Bindable var model: TicketModel
    let done: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.reducesMotion) private var reduceMotion

    private var usesStepper: Bool { typeSize.isAccessibilitySize }

    /// The measured content: it keeps the sheet exactly on it, with no band above or below.
    @State private var contentHeight: CGFloat = 588

    private var detent: PresentationDetent {
        typeSize >= .accessibility5 ? .large : .height(contentHeight)
    }

    var body: some View {
        let reading = model.reading
        let warning = reading.state != .safe
        VStack(spacing: 0) {
            SheetHeader(title: "Leverage", close: done)
                .padding(.vertical, typeSize.isAccessibilitySize ? Spacing.s12 : 0)
                .frame(minHeight: 64)
            // At the largest text the sheet is full height and what does not fit scrolls above Done.
            ScrollIfNeeded(enabled: typeSize >= .accessibility5) {
                VStack(spacing: 0) {
                    ReadingCard(reading: PositionReading(reading), isWarning: warning)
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
                        LeverageRuler(
                            leverage: $model.leverage, maximum: reading.maximum, reading: reading,
                            state: { model.reading(at: $0).state }
                        )
                        .frame(height: 132)
                        .padding(.top, Spacing.s4)
                    }
                    LeverageChips(leverage: $model.leverage, maximum: reading.maximum)
                        .padding(.top, Spacing.s16)
                        .padding(.bottom, Spacing.s16)
                }
            }
            Button("Done", action: Haptics.acting(done))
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

/// The live reading. The card measures its content, so no text size cuts it: small at Safe, with no state, and taller
/// with a warning. It keeps the room of the taller one from the start, and stands at the foot of it.
private struct ReadingCard: View {
    let reading: PositionReading
    let isWarning: Bool

    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            DistanceCard(reading: reading.widest).hidden()
            DistanceCard(reading: reading, showsState: isWarning)
                .accessibilityIdentifier("leverage.card")
        }
        .animation(reduceMotion ? nil : .timingCurve(0.165, 0.84, 0.44, 1, duration: 0.24), value: reading.stateLabel)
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
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Min, 2X, 5X, 10X and Max. The selected chip is solid white with ink text.
private struct LeverageChips: View {
    @Binding var leverage: Int
    let maximum: Int

    @Environment(\.reducesMotion) private var reduceMotion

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
            .buttonStyle(PressStyle())
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("leverage.chip.\(chip.title)")
        }
    }
}
