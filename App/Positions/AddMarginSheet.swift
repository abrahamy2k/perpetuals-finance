import DesignSystem
import SwiftUI
import TradingCore

/// P4 Add margin (Figma 1508:3257): an amount, the reading after on an opaque card with the before and
/// after figures, then Add. The size is unchanged; the liquidation price moves away.
struct AddMarginSheet: View {
    let position: Position
    let markPrice: Decimal
    let rules: TradingRules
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
            position, amount: input.value ?? 0, available: available, markPrice: markPrice, rules: rules
        )
    }

    /// One sheet for the form and the result, at one height: the content cross fades in place. The system moves a sheet
    /// to a new height in one frame, so none is asked for.
    var body: some View {
        ZStack(alignment: .top) {
            if let added {
                AddedMarginResult(added: added, done: cancel)
                    .padding(.horizontal, Spacing.s16)
                    .padding(.top, Spacing.s24)
                    .padding(.bottom, Spacing.s8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(crossFade)
            } else {
                form.transition(crossFade)
            }
        }
        // The outgoing form never makes the stack taller than the sheet, so the result does not move when it leaves.
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .presentationDetents([typeSize.isAccessibilitySize ? .large : .height(contentHeight)])
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
        .interactiveDismissDisabled(write?.isSubmitting == true)
    }

    /// The form leaves in 160 ms, then the result arrives in 200 ms.
    private var crossFade: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.16)),
            removal: .opacity.animation(.easeOut(duration: 0.16)))
    }

    private func apply(_ amount: Decimal) {
        let before = position.snapshot(markPrice: markPrice, rules: rules)
        guard let after = confirm(amount) else {
            // The balance moved while it was sent: back to the form, which says what is available now.
            write = nil
            return
        }
        withAnimation(.easeOut(duration: 0.36)) {
            added = AddedMargin(amount: amount, before: before, after: after)
        }
    }

    private var form: some View {
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Add margin", canClose: write?.isSubmitting != true, close: cancel)
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                VStack(spacing: Spacing.s16) {
                    VStack(spacing: Spacing.s4) {
                        Text(input.display)
                            .textStyle(.wideBalance)
                            .foregroundStyle(Color.textPrimary)
                            .amountLine()
                            .contentTransition(.numericText())
                            .accessibilityLabel("Margin to add, \(input.display)")
                        Text("\(NumberFormat.dollars(available)) available")
                            .textStyle(.wideCaption)
                            .foregroundStyle(Color.textSecondary)
                    }
                    chips
                    reading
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
                Haptics.light()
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
        .onDisappear { write?.detach() }
    }

    /// The message or the card. It keeps the room of the longest reading from the start, so the sheet does not change
    /// height when an amount is chosen.
    private var reading: some View {
        ZStack(alignment: .top) {
            if !typeSize.isAccessibilitySize {
                AfterCard(
                    now: position.snapshot(markPrice: markPrice, rules: rules), result: longestResult,
                    reachSafeChosen: true
                )
                .hidden()
            }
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
                // Visible on open with the position now; a valid amount steps it to the after reading.
                // Clearing the amount returns to now.
                AfterCard(
                    now: position.snapshot(markPrice: markPrice, rules: rules),
                    result: validResult, reachSafeChosen: chosenChip == "Reach Safe")
            }
        }
    }

    /// The first chip's reading, the one with most to say, or any where there are no chips.
    private var longestResult: AddMarginResult? {
        let amount = AddMarginChips.chips(position, markPrice: markPrice, rules: rules).first?.amount ?? 1
        let state = AddMarginState.evaluate(
            position, amount: amount, available: amount, markPrice: markPrice, rules: rules)
        if case .valid(let result) = state { return result }
        return nil
    }

    /// Reach Safe first (Caution and Danger), then Leave Danger (Danger only), computed by the core. Same style,
    /// none selected on open: order is the only emphasis (v2.4).
    @ViewBuilder private var chips: some View {
        let chips = AddMarginChips.chips(position, markPrice: markPrice, rules: rules)
        if !chips.isEmpty {
            // Left aligned with an 8 pt gap (design-system.md §17.3).
            HStack(spacing: Spacing.s8) {
                ForEach(chips, id: \.title) { chip in
                    let selected = chosenChip == chip.title
                    Button {
                        input.clear()
                        input.paste(NumberFormat.fixedPlain(chip.amount, scale: 0))
                        chosenChip = chip.title
                    } label: {
                        Text("\(chip.title) \(NumberFormat.wholeOrCents(chip.amount))")
                            .textStyle(.labelChip)
                            .foregroundStyle(selected ? Color.bgCanvas : Color.textPrimary)
                            .padding(.horizontal, Spacing.s16)
                            .frame(minHeight: 36)
                            .background(Capsule().fill(selected ? Color.textPrimary : Color.surfaceTintStrongOpaque))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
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
                return AddMarginState.aboveSizeText(maximum: maximum, size: position.size)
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
    /// Safe's rule shows under the card when Reach Safe is chosen.
    var reachSafeChosen = false

    @Environment(\.dynamicTypeSize) private var typeSize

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
                DistanceLine(text: reading.distanceText, state: reading.state)
                    .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
                if let label {
                    HStack(spacing: Spacing.s8) {
                        if reading.state == .danger {
                            Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                        }
                        Text(label).textStyle(.bodyStrong)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.9)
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

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text("State").textStyle(.wideLabel).foregroundStyle(Color.textSecondaryStrong)
            if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.s12) }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s4) {
                word(before, beforeState)
                Text("\u{2192}").foregroundStyle(Color.textSecondary)
                word(after, afterState)
            }
            .textStyle(.widePrice)
            .amountLine()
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
