import DesignSystem
import SwiftUI
import TradingCore

/// Close (Figma 1508:3038): 25, 50, 75 or 100% of the size, or a size typed on the keypad, the
/// estimate after fees, then Close. A close that would leave under the minimum margin is not offered.
struct CloseSheet: View {
    /// The position now.
    let current: PositionSnapshot
    let rules: TradingRules
    let confirm: (Decimal) -> Void
    let cancel: () -> Void
    var answer = OrderAnswer.filled
    /// The account an unknown write is handed to.
    var session: HomeModel?

    @State private var write: WriteFlow?
    /// What it was sent with. On its way out the sheet keeps these figures: the position under it has already changed.
    @State private var sent: PositionSnapshot?

    private var snapshot: PositionSnapshot { sent ?? current }

    @State private var chip: Decimal? = .exact("0.5")
    /// A size typed on the keypad, in dollars, in place of a chip.
    @State private var typed = AmountInput()
    @State private var contentHeight: CGFloat = 520
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pricesStale) private var stale

    private var share: Decimal {
        if let chip { return chip }
        let size = snapshot.position.size
        guard let amount = typed.value, size > 0 else { return 0 }
        // The size as it is shown is all of it, also when it carries parts of a cent.
        return amount == size.cents ? 1 : amount / size
    }

    /// A typed size above the position's size is not a close (as on web).
    private var overSize: Bool { share > 1 }

    private var allowed: Bool {
        share > 0 && !overSize
            && CloseEstimate.canClose(margin: snapshot.position.margin, share: share, rules: rules)
    }

    /// The action and its share, nothing else: the result is in the rows above.
    private var closeTitle: String { allowed ? "Close \(CloseEstimate.shareText(share))" : "Close" }

    /// One line under the amount: what comes back, or the size that bounds it when the amount is not valid.
    @ViewBuilder private func amountCaption(_ estimate: CloseEstimate) -> some View {
        if allowed {
            Text("Back to available " + NumberFormat.dollars(estimate.cashBack))
                .textStyle(.bodyStrong)
                .foregroundStyle(Color.textPrimary)
                .accessibilityIdentifier("close.backToAvailable")
        } else {
            Text("Of the \(NumberFormat.dollars(snapshot.position.size)) size")
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondary)
                .accessibilityIdentifier("close.size")
        }
    }

    private func figures(share: Decimal) -> some View {
        let estimate = snapshot.closeEstimate(share: share, rules: rules)
        let result = estimate.resultAfterFees.cents
        return VStack(spacing: Spacing.s12) {
            // The one result after fees, first and in its colour: the open fee of the closed share counts too, as in
            // history. Then the fees it already has inside.
            FigureRow(
                label: "Result after fees", value: NumberFormat.signedDollars(result),
                valueColor: result == 0 ? .textPrimary : result > 0 ? .textGain : .textLoss)
            FigureRow(label: CloseEstimate.feesLabel, value: NumberFormat.dollars(estimate.feesOpenAndClose))
            if share < 1 {
                FigureRow(label: "Left open", value: "\(NumberFormat.dollars(estimate.remaining.margin)) margin")
                FigureRow(
                    label: "Liquidation price",
                    value: (estimate.liquidationPrice > 0 ? "Still " : "")
                        + NumberFormat.liquidationPrice(
                            estimate.liquidationPrice, direction: snapshot.position.direction)
                )
            }
        }
        .padding(Spacing.s16)
        .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }

    var body: some View {
        let position = snapshot.position
        let estimate = snapshot.closeEstimate(share: share, rules: rules)
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Close", canClose: write?.isSubmitting != true, close: cancel)
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                VStack(spacing: Spacing.s16) {
                    VStack(spacing: Spacing.s4) {
                        Text(
                            chip == nil && !typed.isEmpty
                                ? typed.display : NumberFormat.dollars(position.size - estimate.remaining.size)
                        )
                        .textStyle(.wideBalance)
                        .foregroundStyle(Color.textPrimary)
                        .amountLine()
                        .contentTransition(.numericText())
                        // The two lines share one height, so nothing below moves while typing.
                        amountCaption(estimate).frame(minHeight: 22)
                    }
                    .accessibilityElement(children: .combine)
                    HStack(spacing: Spacing.s8) {
                        ForEach(CloseEstimate.shares, id: \.self) { option in
                            chip(option, position: position)
                        }
                    }
                    // The room of a partial close stays when all of it is chosen, so the sheet keeps its height.
                    ZStack(alignment: .top) {
                        if !typeSize.isAccessibilitySize { figures(share: .exact("0.5")).hidden() }
                        figures(share: share)
                    }
                }
            }
            if stale { WritesPausedLine() }
            if let line = writeLine {
                Text(line).textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("close.writeLine")
            }
            Button(writeTitle ?? closeTitle) {
                Haptics.light()
                let flow = write ?? WriteFlow(answer: answer, session: session)
                write = flow
                let chosen = share
                flow.submit(
                    pending: .close(
                        positionID: snapshot.position.id, share: chosen, markPrice: snapshot.markPrice),
                    closeSheet: { cancel() },
                    {
                        sent = current
                        confirm(chosen)
                    })
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!allowed || stale || write?.isBusy == true)
            .accessibilityIdentifier("close.confirm")
            if share > 0 && !allowed {
                Text(
                    overSize
                        ? "You can close up to \(NumberFormat.dollars(snapshot.position.size))."
                        : "Leave at least \(NumberFormat.dollars(rules.minimumMargin)) of margin, "
                            + "or close 100%."
                )
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textPrimary)
                .accessibilityIdentifier("close.minimum")
            }
            Keypad(identifier: "close.key") { key in
                // A share fills its amount: a digit starts again, Delete edits what is shown.
                if chip != nil { typed.fill(NumberFormat.dollars(position.size - estimate.remaining.size)) }
                chip = nil
                typed.press(key)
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
        .sheetMaterial(isSending: write?.isSubmitting == true)
        .presentationCornerRadius(Radius.sheet)
        .interactiveDismissDisabled(write?.isSubmitting == true)
        .onDisappear { write?.detach() }
    }

    private var writeTitle: String? {
        switch write?.phase {
        case .submitting?: "Closing\u{2026}"
        case .unknown?, .stillChecking?: "Checking\u{2026}"
        case .rejected?: "Try again"
        default: nil
        }
    }

    private var writeLine: String? {
        let base = snapshot.position.marketSymbol.replacingOccurrences(of: "-USD", with: "")
        switch write?.phase {
        case .rejected?:
            return write?.resolvedText
                ?? "Not closed. \(base) moved more than 0.5%."
        case .unknown?:
            return "No answer yet. It may have closed. You can leave this screen."
        case .stillChecking?: return PendingCopy.closeStillChecking
        default: return nil
        }
    }

    private func chip(_ option: Decimal, position: Position) -> some View {
        let selected = option == chip
        let allowed = CloseEstimate.canClose(margin: position.margin, share: option, rules: rules)
        let title = "\(NSDecimalNumber(decimal: option * 100).intValue)%"
        return Button {
            chip = option
            typed.clear()
        } label: {
            Text(title)
                .textStyle(.labelChip)
                .foregroundStyle(selected ? Color.bgCanvas : Color.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background { ChipSurface(isSelected: selected) }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(!allowed)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(allowed ? "" : "It would leave less than the minimum margin")
        .accessibilityIdentifier("close.chip.\(title)")
    }
}
