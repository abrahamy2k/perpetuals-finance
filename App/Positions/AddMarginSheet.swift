import DesignSystem
import SwiftUI
import TradingCore

/// P4 Add margin (Figma 1508:3257): an amount, the reading after on an opaque card with the before and
/// after figures, then Add. The size is unchanged; the liquidation price moves away.
struct AddMarginSheet: View {
    let position: Position
    let markPrice: Decimal
    let available: Decimal
    let confirm: (Decimal) -> Void
    let cancel: () -> Void
    var answer = OrderAnswer.filled

    @State private var input = AmountInput()
    @State private var write: WriteFlow?
    /// The chip that filled the amount; typing clears it.
    @State private var chosenChip: String?
    @State private var contentHeight: CGFloat = 640
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pricesStale) private var stale

    private var state: AddMarginState {
        AddMarginState.evaluate(
            position, amount: input.value ?? 0, available: available, markPrice: markPrice, rules: DemoData.rules
        )
    }

    var body: some View {
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Add margin", close: cancel)
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                VStack(spacing: Spacing.s16) {
                    VStack(spacing: Spacing.s4) {
                        Text(input.display)
                            .textStyle(.wideBalance)
                            .foregroundStyle(Color.textPrimary)
                            .contentTransition(.numericText())
                            .accessibilityLabel("Margin to add, \(input.display)")
                        Text("\(NumberFormat.dollars(available)) available")
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondary)
                    }
                    chips
                    if let message = message {
                        Text(message)
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textPrimary)
                            .padding(Spacing.s12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                Color.surfaceGlass, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                            )
                            .accessibilityIdentifier("addMargin.message")
                    } else if case .valid(let result) = state {
                        AfterCard(result: result)
                    }
                }
            }
            if stale { WritesPausedLine() }
            if let line = writeLine {
                Text(line).textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("addMargin.writeLine")
            }
            Button(writeTitle ?? addTitle) {
                guard case .valid = state, let amount = input.value else { return }
                let flow = write ?? WriteFlow(answer: answer)
                write = flow
                flow.submit { confirm(amount) }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!isValid || stale || write?.isBusy == true)
            .accessibilityIdentifier("addMargin.confirm")
            Keypad(identifier: "addMargin.key") { key in
                input.press(key)
                chosenChip = nil
                if write?.phase == .rejected { write = nil }
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s16)
        .padding(.bottom, Spacing.s8)
        .fixedSize(horizontal: false, vertical: !typeSize.isAccessibilitySize)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            contentHeight = ceil($0 / 4) * 4
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([typeSize.isAccessibilitySize ? .large : .height(contentHeight)])
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
    }

    /// Leave Danger (Danger only) and Reach Safe (Caution and Danger), computed by the core.
    @ViewBuilder private var chips: some View {
        let chips = AddMarginChips.chips(position, markPrice: markPrice, rules: DemoData.rules)
        if !chips.isEmpty {
            HStack(spacing: Spacing.s8) {
                ForEach(chips, id: \.title) { chip in
                    let selected = chosenChip == chip.title
                    Button("\(chip.title) \(NumberFormat.wholeOrCents(chip.amount))") {
                        input.clear()
                        input.paste(NumberFormat.fixedPlain(chip.amount, scale: 0))
                        chosenChip = chip.title
                    }
                    .textStyle(.labelChip)
                    .foregroundStyle(selected ? Color.bgCanvas : Color.textPrimary)
                    .padding(.horizontal, Spacing.s16)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(selected ? Color.textPrimary : Color.surfaceTintStrongOpaque))
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("addMargin.chip.\(chip.title)")
                }
            }
        }
    }

    private var writeTitle: String? {
        switch write?.phase {
        case .submitting?: "Adding\u{2026}"
        case .unknown?: "Checking\u{2026}"
        case .rejected?: "Try again"
        default: nil
        }
    }

    private var writeLine: String? {
        switch write?.phase {
        case .rejected?: "Not added. Nothing was charged. Try again."
        case .unknown?: "We could not confirm this change. It may have gone through. Checking your position."
        default: nil
        }
    }

    private var isValid: Bool {
        if case .valid = state { return true }
        return false
    }

    private var addTitle: String {
        guard let amount = input.value, amount > 0 else { return "Add margin" }
        return "Add \(NumberFormat.wholeOrCents(amount))"
    }

    /// No after figures for an invalid amount.
    private var message: String? {
        for issue in state.issues {
            switch issue {
            case .aboveAvailable(let available):
                return "You have \(NumberFormat.dollars(available)) available. Add funds or lower the amount."
            case .aboveSize(let maximum):
                return "You can add up to \(NumberFormat.dollars(maximum)) to this position."
            }
        }
        return nil
    }
}

private struct AfterCard: View {
    let result: AddMarginResult

    var body: some View {
        let before = PositionReading(snapshot: result.before)
        let after = PositionReading(snapshot: result.after)
        let direction = result.position.direction
        VStack(alignment: .leading, spacing: Spacing.s12) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: Spacing.s8) {
                    if after.state == .danger {
                        Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    }
                    Text(after.stateWord).textStyle(.bodyStrong)
                }
                .foregroundStyle(after.state == .danger ? Color.riskDanger : Color.textPrimary)
                Spacer()
                Text(after.distanceText).textStyle(.distanceFullSafe).foregroundStyle(Color.textPrimary)
                Text("to liquidation").textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
            }
            MeterLine(fraction: after.meter.fraction, state: after.state).frame(height: 12)
            Text("After: liquidation at " + price(result.after.liquidationPrice, direction))
                .textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
            Text("Before: \(before.distanceText) to liquidation at " + price(result.before.liquidationPrice, direction))
                .textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
            FigureRow(
                label: "Liquidation price",
                value: arrow(
                    price(result.before.liquidationPrice, direction), price(result.after.liquidationPrice, direction)
                )
            )
            FigureRow(label: "State", value: "\(before.stateWord) \u{2192} \(after.stateWord)")
            FigureRow(
                label: "Margin",
                value: arrow(
                    NumberFormat.dollars(result.before.position.margin), NumberFormat.dollars(result.position.margin)
                )
            )
            FigureRow(
                label: "Leverage",
                value: "\(NumberFormat.effectiveLeverage(result.before.effectiveLeverage)) \u{2192} "
                    + NumberFormat.effectiveLeverage(result.after.effectiveLeverage)
            )
        }
        .padding(Spacing.s16)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("addMargin.card")
    }

    private func arrow(_ before: String, _ after: String) -> String {
        "\(before) \u{2192} \(after)"
    }

    private func price(_ value: Decimal, _ direction: Direction) -> String {
        NumberFormat.liquidationPrice(value, direction: direction)
    }
}
