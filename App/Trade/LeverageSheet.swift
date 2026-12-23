import DesignSystem
import SwiftUI
import TradingCore

/// The Leverage sheet (design-system.md §14.6 and §14.5, motion.md §12 rev 5.6).
/// Bottom anchored: the sheet is 558 pt at Safe and 586 with a warning (AX stepper 494 and 522).
/// The card grows by 28 pt when the reason line arrives and the sheet grows upward by the same,
/// on the same 240 ms step, so the ruler, chips and Done never move.
struct LeverageSheet: View {
    @Bindable var model: TicketModel
    /// Leaves without the change.
    let close: () -> Void
    let done: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sheetRoom) private var room

    /// Too tall for the phone at this text size: the reading scrolls and Done stays.
    private var scrolls: Bool { typeSize >= .accessibility5 || contentHeight > room }

    private var usesStepper: Bool { typeSize.isAccessibilitySize }

    /// The measured content: 558 or 586 pt with the ruler (494 or 522 with the stepper) when the layout
    /// matches §14.6. Measuring keeps the sheet exactly on its content, with no band above or below.
    @State private var contentHeight: CGFloat = 558

    private var detent: PresentationDetent {
        scrolls ? .large : .height(contentHeight)
    }

    var body: some View {
        let reading = model.reading
        let warning = reading.state != .safe
        VStack(spacing: 0) {
            SheetHeader(title: "Leverage", close: close)
                .padding(.top, Spacing.s16)
                .padding(.bottom, Spacing.s4)
            ScrollIfNeeded(enabled: scrolls) {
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
                            .textStyle(.bodyDefault)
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
                            rules: model.market.rules
                        )
                        .frame(height: 132)
                        .padding(.top, Spacing.s4)
                    }
                    LeverageChips(leverage: $model.leverage, maximum: reading.maximum)
                        .padding(.top, Spacing.s16)
                        .padding(.bottom, Spacing.s16)
                }
            }
            Button("Done", action: done)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, Spacing.s8)
                // Done's bottom sits 8 pt above the bottom safe area: 42 pt from the edge at 874 (Figma).
                .padding(.bottom, Spacing.s8)
                .accessibilityIdentifier("leverage.done")
        }
        .padding(.horizontal, Spacing.s16)
        .fixedSize(horizontal: false, vertical: !scrolls)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            if !scrolls { contentHeight = ceil($0) }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1), value: reading.leverage)
        .animation(reduceMotion ? nil : .timingCurve(0.165, 0.84, 0.44, 1, duration: 0.24), value: warning)
        .presentationDetents([detent])
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
    }
}

// MARK: - Reading card

/// The live reading on an opaque card: figure, meter and, in Caution and Danger, the state with its cause.
/// 104 pt at Safe; the state line adds 28 pt.
private struct ReadingCard: View {
    let reading: LeverageReading

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let warning = reading.state != .safe
        let height: CGFloat? = typeSize.isAccessibilitySize ? nil : (warning ? 132 : 104)
        DistanceReading(reading: PositionReading(leverage: reading), size: .sheet, showsState: warning)
            .padding(Spacing.s16)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
            .clipped()
            .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .animation(
                reduceMotion ? nil : .timingCurve(0.165, 0.84, 0.44, 1, duration: 0.24), value: reading.state
            )
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("leverage.card")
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
                .accessibilityLabel("Leverage \(leverage)X, from 1X to \(maximum)X")
            Spacer(minLength: Spacing.s8)
            button("plus", label: "Raise leverage", enabled: leverage < maximum) { leverage += 1 }
        }
        .sensoryFeedback(.selection, trigger: leverage)
        .onChange(of: leverage) { _, new in AccessibilityNotification.Announcement("\(new)X").post() }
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
        .buttonStyle(.press)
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
            .buttonStyle(.press)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("leverage.chip.\(chip.title)")
        }
    }
}
