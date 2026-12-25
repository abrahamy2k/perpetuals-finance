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
    @State private var chosenChip: AddMarginChips.Chip?
    @State private var addingFunds = false
    @State private var contentHeight: CGFloat = 640
    @State private var resultHeight: CGFloat = 400
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.sheetRoom) private var room
    @Environment(\.pricesStale) private var stale

    private var state: AddMarginState {
        AddMarginState.evaluate(
            position, amount: input.value ?? 0, available: available, markPrice: markPrice, rules: rules
        )
    }

    /// Too tall for the phone at this text size: the figures scroll and the buttons stay.
    private var scrolls: Bool { typeSize.isAccessibilitySize || contentHeight > room }

    /// One sheet for the form and the result: the content cross fades in place and the system moves the height.
    var body: some View {
        ZStack(alignment: .top) {
            if let added {
                AddedMarginResult(added: added, done: cancel) { resultHeight = $0 }
                    .transition(crossFade)
            } else {
                form.transition(crossFade)
            }
        }
        // The outgoing form is taller than the result's sheet: it never makes the stack taller than the sheet, so the
        // result does not move when the form leaves.
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .presentationDetents(detents)
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
    }

    private var detents: Set<PresentationDetent> {
        if typeSize.isAccessibilitySize || (scrolls && added == nil) { return [.large] }
        return [.height(added == nil ? contentHeight : resultHeight)]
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
            SheetHeader(title: "Add margin", isSending: write?.phase == .submitting, close: cancel)
            ScrollIfNeeded(enabled: scrolls) {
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
                    chipRow
                    // The position now; a valid amount steps it to where it would leave it (design-system.md §18.1).
                    AfterCard(
                        now: position.snapshot(markPrice: markPrice, rules: rules),
                        result: validResult, reachSafeChosen: chosenChip?.title == AddMarginChips.reachSafe,
                        dayMove: session?.dayMove(symbol: position.marketSymbol))
                }
            }
            if let note { InlineNote(text: note, identifier: "addMargin.message") }
            if stale && write?.isBusy != true { WritesPausedLine() }
            if needsFunds {
                Button("Add funds") { addingFunds = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("addMargin.addFunds")
            } else {
                addButton
            }
            Keypad(identifier: "addMargin.key", typed: input.display) { key in
                guard write?.isBusy != true else { return }
                input.press(key)
                chosenChip = nil
                if write?.phase == .rejected { write = nil }
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s16)
        .padding(.bottom, Spacing.s8)
        .fixedSize(horizontal: false, vertical: !scrolls)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            if !scrolls { contentHeight = ceil($0 / 4) * 4 }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .interactiveDismissDisabled(write?.phase == .submitting)
        .onDisappear { write?.detach() }
        // A chosen chip takes the amount up with the price until it is sent.
        .onChange(of: chips) { _, chips in
            guard write?.isBusy != true, let chosen = chosenChip,
                let now = chips.first(where: { $0.title == chosen.title }), now.amount > chosen.amount
            else { return }
            choose(now)
        }
        .modifier(NestedAddFunds(isPresented: $addingFunds, session: session))
    }

    private var addButton: some View {
        Button {
            guard case .valid = state, let amount = input.value else { return }
            let flow = write ?? WriteFlow(answer: answer, session: session)
            write = flow
            flow.submit(
                pending: .addMargin(positionID: position.id, amount: amount), closeSheet: { cancel() },
                { apply(amount) })
        } label: {
            BusyLabel(title: writeTitle ?? addTitle, isBusy: write?.phase == .submitting)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!isValid || stale || write?.isBusy == true)
        .accessibilityIdentifier("addMargin.confirm")
    }

    private var chips: [AddMarginChips.Chip] {
        AddMarginChips.following(
            AddMarginChips.chips(position, markPrice: markPrice, rules: rules), chosen: chosenChip)
    }

    private func choose(_ chip: AddMarginChips.Chip) {
        input.fill(chip.amount, scale: 0)
        chosenChip = chip
    }

    /// Reach Safe first (Caution and Danger), then Leave Danger (Danger only), computed by the core. Same style,
    /// none selected on open: order is the only emphasis (v2.4).
    @ViewBuilder private var chipRow: some View {
        if !chips.isEmpty {
            // Left aligned with an 8 pt gap (design-system.md §17.3).
            HStack(spacing: Spacing.s8) {
                ForEach(chips, id: \.title) { chip in
                    SheetChip(
                        title: "\(chip.title) \(NumberFormat.wholeOrCents(chip.amount))",
                        isSelected: chosenChip?.title == chip.title
                    ) {
                        choose(chip)
                        if write?.phase == .rejected { write = nil }
                    }
                    .accessibilityIdentifier("addMargin.chip.\(chip.title)")
                }
            }
            .disabled(write?.isBusy == true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var writeTitle: String? {
        switch write?.phase {
        case .submitting?: "Adding \(input.display)\u{2026}"
        case .unknown?, .stillChecking?: "Checking\u{2026}"
        case .rejected?: "Try again"
        default: nil
        }
    }

    /// What is wrong with the amount, or what happened to it. The size comes first: no amount of funds takes margin
    /// past it, unless there are not even funds for that much.
    private var note: String? {
        switch write?.phase {
        case .rejected?: return write?.resolvedText ?? "Not added. Nothing was charged."
        case .unknown?: return "No answer yet. It may have been added. You can leave this screen."
        case .stillChecking?: return PendingCopy.stillChecking
        default: break
        }
        if let sizeLimit { return "You can add up to \(NumberFormat.dollars(sizeLimit))." }
        return isAboveAvailable ? "More than you have available." : nil
    }

    private var sizeLimit: Decimal? {
        for case .aboveSize(let maximum) in state.issues where maximum <= available { return maximum }
        return nil
    }

    private var isAboveAvailable: Bool {
        state.issues.contains { if case .aboveAvailable = $0 { true } else { false } }
    }

    private var needsFunds: Bool {
        sizeLimit == nil && isAboveAvailable && write?.isBusy != true && session != nil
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
        "Add \(input.isEmpty ? "$0" : input.display)"
    }
}

/// Add funds over the sheet, which keeps its amount.
private struct NestedAddFunds: ViewModifier {
    @Binding var isPresented: Bool
    let session: HomeModel?

    func body(content: Content) -> some View {
        if let session {
            content.addFundsSheet(isPresented: $isPresented, session: session)
        } else {
            content
        }
    }
}

/// The preview: the reading after on its card, with the position now as the hollow marker.
/// Below the card, Safe's rule and Leverage: the card says the rest.
/// The text comes from the core's `AddMarginPreviewCopy`, which the shared vectors check.
private struct AfterCard: View {
    /// The position now, shown before any amount is chosen.
    let now: PositionSnapshot
    /// The fresh recompute for a valid amount; nil while nothing valid is typed.
    let result: AddMarginResult?
    /// Safe's rule shows under the card when Reach Safe is chosen.
    var reachSafeChosen = false
    /// The market's move over a day, shown under the meter while no warning applies.
    var dayMove: String?

    /// "2.9% to liquidation. Caution, under 5% to liquidation. Liquidation price $0.2087."
    static func spoken(_ distance: String, label: String?, liquidation: String) -> String {
        let state: String = label.map { $0.replacingOccurrences(of: " \u{00B7}", with: ",") + ". " } ?? ""
        let price: String = liquidation.replacingOccurrences(of: "Liquidation at", with: "Liquidation price")
        return distance + " to liquidation. " + state + price + "."
    }

    var body: some View {
        let shown = result?.after ?? now
        let reading = PositionReading(snapshot: shown, dayMove: dayMove)
        let label = shown.assessment.label
        let liquidation =
            NumberFormat.liquidationSentence(shown.liquidationPrice, direction: now.position.direction)
        let copy = result.map { AddMarginPreviewCopy($0, reachSafeChosen: reachSafeChosen) }
        VStack(alignment: .leading, spacing: Spacing.s8) {
            // The hollow marker keeps the position now once an after reading is shown.
            DistanceSheetCard(
                reading: reading, before: result.map { _ in PositionReading(snapshot: now) }, rolls: result != nil
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.spoken(reading.distanceText, label: label, liquidation: liquidation))
            .accessibilityIdentifier("addMargin.card")
            if let copy {
                if let rule = copy.safeRule {
                    Text(rule)
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("addMargin.safeRule")
                }
                FigureRow(label: "Leverage", value: copy.leverageRow)
            }
        }
    }
}
