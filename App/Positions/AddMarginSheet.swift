import DesignSystem
import SwiftUI
import TradingCore

/// P4 Add margin (Figma 1508:3257): an amount, the reading after on an opaque card with the before and
/// after figures, then Add. The size is unchanged; the liquidation price moves away.
struct AddMarginSheet: View {
    let position: Position
    let markPrice: Decimal
    let available: Decimal
    /// Adds the margin and returns the position after it, for the Added result.
    let confirm: (Decimal) -> PositionSnapshot?
    let cancel: () -> Void
    var answer = OrderAnswer.filled
    /// The account an unknown write is handed to (flows.md §6 v2.5).
    var session: HomeModel?

    @State private var input = AmountInput()
    @State private var write: WriteFlow?
    /// Set once the margin is added: the sheet shows the Added result instead of the form.
    @State private var added: AddedMargin?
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
        if let added {
            AddedMarginResult(added: added, done: cancel)
                .padding(.horizontal, Spacing.s16)
                .padding(.top, Spacing.s24)
                .padding(.bottom, Spacing.s8)
                .presentationDetents([.medium, .large])
                .sheetMaterial()
                .presentationCornerRadius(Radius.sheet)
        } else {
            form
        }
    }

    private func apply(_ amount: Decimal) {
        let before = position.snapshot(markPrice: markPrice, rules: DemoData.rules)
        if let after = confirm(amount) { added = AddedMargin(amount: amount, before: before, after: after) }
    }

    private var form: some View {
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
                    } else {
                        // Visible on open with the position now; a valid amount steps it to the after reading
                        // (design-system.md §18.1). Clearing the amount returns to now.
                        AfterCard(
                            now: position.snapshot(markPrice: markPrice, rules: DemoData.rules),
                            result: validResult, reachSafeChosen: chosenChip == "Reach Safe")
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
                let flow = write ?? WriteFlow(answer: answer, session: session)
                write = flow
                flow.submit(
                    pending: .addMargin(positionID: position.id, amount: amount), closeSheet: { cancel() },
                    { apply(amount) })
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
        .onDisappear { write?.detach() }
    }

    /// Reach Safe first (Caution and Danger), then Leave Danger (Danger only), computed by the core. Same style,
    /// none selected on open: order is the only emphasis (v2.4).
    @ViewBuilder private var chips: some View {
        let chips = AddMarginChips.chips(position, markPrice: markPrice, rules: DemoData.rules)
        if !chips.isEmpty {
            // Left aligned with an 8 pt gap (design-system.md §17.3).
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
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var writeTitle: String? {
        switch write?.phase {
        case .submitting?: "Adding\u{2026}"
        case .unknown?, .stillChecking?: "Checking\u{2026}"
        case .rejected?: "Try again"
        default: nil
        }
    }

    private var writeLine: String? {
        switch write?.phase {
        case .rejected?: write?.resolvedText ?? "Not added. Nothing was charged. Try again."
        case .unknown?:
            "We could not confirm this change. It may have gone through. Checking your position. "
                + "You can close this. The position shows Pending until it clears."
        case .stillChecking?: PendingCopy.stillChecking
        default: nil
        }
    }

    private var validResult: AddMarginResult? {
        if case .valid(let result) = state { return result }
        return nil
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

/// The preview (flows.md §5 F v2.4, DistanceMeter Full): line 1 the after figure and "to liquidation", never
/// broken inside the phrase; line 2 the full after label on its own line; the track; the liquidation price.
/// Below the card, Leverage and State, where the State row takes the row label so Caution keeps its threshold.
/// The text comes from the core's `AddMarginPreviewCopy`, which the shared vectors check.
private struct AfterCard: View {
    @Environment(\.dangerColor) private var dangerColor
    /// The position now, shown before any amount is chosen.
    let now: PositionSnapshot
    /// The fresh recompute for a valid amount; nil while nothing valid is typed.
    let result: AddMarginResult?
    /// Safe's rule shows under the card when Reach Safe is chosen (Abraham, 21 Dec 2026).
    var reachSafeChosen = false

    /// "2.9% to liquidation. Caution, under 5% to liquidation. Liquidation price $0.2087."
    static func spoken(_ distance: String, label: String?, liquidation: String) -> String {
        let state: String = label.map { $0.replacingOccurrences(of: " \u{00B7}", with: ",") + ". " } ?? ""
        let price: String = liquidation.replacingOccurrences(of: "Liquidation at", with: "Liquidation price")
        return distance + " to liquidation. " + state + price + "."
    }

    var body: some View {
        let shown = result?.after ?? now
        let reading = PositionReading(snapshot: shown)
        let label = shown.assessment.label
        let liquidation =
            "Liquidation at " + NumberFormat.liquidationPrice(shown.liquidationPrice, direction: now.position.direction)
        let copy = result.map { AddMarginPreviewCopy($0, reachSafeChosen: reachSafeChosen) }
        VStack(alignment: .leading, spacing: Spacing.s8) {
            VStack(alignment: .leading, spacing: Spacing.s8) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                    DistanceFigure(text: reading.distanceText, state: reading.state)
                    Text("to liquidation").textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                if let label {
                    HStack(spacing: Spacing.s8) {
                        if reading.state == .danger {
                            Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                        }
                        Text(label).textStyle(.bodyStrong).lineLimit(1).minimumScaleFactor(0.9)
                    }
                    .foregroundStyle(reading.state == .danger ? dangerColor : Color.textSecondary)
                }
                // The hollow marker keeps the position now once an after reading is shown.
                MeterLine(
                    fraction: reading.meter.fraction, state: reading.state,
                    before: result.map { _ in (PositionReading(snapshot: now).meter.fraction, now.assessment.state) }
                )
                .frame(height: 12)
                Text(liquidation).textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
            }
            .padding(Spacing.s16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.spoken(reading.distanceText, label: label, liquidation: liquidation))
            .accessibilityIdentifier("addMargin.card")
            if let copy, let result {
                if let rule = copy.safeRule {
                    Text(rule)
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("addMargin.safeRule")
                }
                FigureRow(label: "Leverage", value: copy.leverageRow)
                StateChangeRow(
                    before: copy.stateBefore, beforeState: result.before.assessment.state,
                    after: copy.stateAfter, afterState: result.after.assessment.state
                )
                .accessibilityLabel("State, \(copy.stateRow)")
                .accessibilityIdentifier("addMargin.stateRow")
            }
        }
    }
}

/// The State row (design-system.md §17.3): each side in its own style. Danger keeps its 12 pt triangle and
/// risk colour; Caution is grey with its threshold; Safe is the plain word.
private struct StateChangeRow: View {
    @Environment(\.dangerColor) private var dangerColor
    let before: String
    let beforeState: RiskState
    let after: String
    let afterState: RiskState

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("State").textStyle(.wideLabel).foregroundStyle(Color.textSecondaryStrong)
            Spacer(minLength: Spacing.s12)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s4) {
                word(before, beforeState)
                Text("\u{2192}").foregroundStyle(Color.textSecondary)
                word(after, afterState)
            }
            .textStyle(.widePrice)
            .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
    }

    @ViewBuilder private func word(_ text: String, _ state: RiskState) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s4) {
            if state == .danger {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(text)
        }
        .foregroundStyle(MeterLine.color(state, danger: dangerColor))
    }
}

struct AddedMargin: Equatable {
    let amount: Decimal
    let before: PositionSnapshot
    let after: PositionSnapshot
}

/// P4 Added (Figma 1737:11650, proposal A): the room coming back, confirmed in the type. "4.3% → 6.9% to
/// liquidation": the before figure in its state style and text/secondary (the past), the after figure in
/// text/primary stepping once from the before style to its own on arrival. Then the headline, the rows and the note.
private struct AddedMarginResult: View {
    let added: AddedMargin
    let done: () -> Void

    @State private var arrived = false

    var body: some View {
        let copy = AddMarginResultCopy(amount: added.amount, before: added.before, after: added.after)
        VStack(spacing: Spacing.s16) {
            Image(systemName: "checkmark")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Color.brandAccentSoft)
                .frame(width: 52, height: 52)
                .background(Color.surfaceGlass, in: Circle())
                .accessibilityHidden(true)
            Text(copy.headline)
                .textStyle(.brandButton)
                .foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("addMargin.result")
            // The after figure at display size (40 pt, capped at 64) in its state width; the before figure smaller
            // and grey, the past.
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                DistanceFigure(text: copy.beforeFigure, state: added.before.assessment.state, color: .textSecondary)
                Text("\u{2192}").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
                DistanceFigure(
                    text: copy.afterFigure,
                    state: arrived ? added.after.assessment.state : added.before.assessment.state,
                    size: .display)
                Text("to liquidation").textStyle(.wideCaption).foregroundStyle(Color.textSecondaryStrong)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(copy.changeLine.replacingOccurrences(of: "\u{2192}", with: "to"))
            .accessibilityIdentifier("addMargin.change")
            VStack(spacing: Spacing.s12) {
                FigureRow(label: "Margin", value: copy.marginRow)
                FigureRow(label: "Leverage", value: copy.leverageRow)
                FigureRow(label: "State", value: copy.stateRow)
            }
            Text(copy.note)
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Done", action: done)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("addMargin.done")
        }
        .onAppear { arrived = true }
    }
}
