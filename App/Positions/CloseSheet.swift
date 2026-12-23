import DesignSystem
import SwiftUI
import TradingCore

/// P3 Close (Figma 1508:3038): 25, 50, 75 or 100% of the size, or a size typed on the keypad, the
/// estimate after fees, then Close. A close that would leave under the minimum margin is not offered.
struct CloseSheet: View {
    /// The position at the price of now.
    let latest: PositionSnapshot
    let confirm: (Decimal) -> Void
    let cancel: () -> Void
    var answer = OrderAnswer.filled
    /// The account an unknown write is handed to (flows.md §6 v2.5).
    var session: HomeModel?

    @State private var write: WriteFlow?

    @State private var chip: Decimal? = .exact("0.5")
    /// A size typed on the keypad, in dollars, in place of a chip.
    @State private var typed = AmountInput()
    @State private var contentHeight: CGFloat = 520
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pricesStale) private var stale

    /// The position as it was when the press on the button began: under a finger the figures stand still.
    @State private var held: PositionSnapshot?

    private var snapshot: PositionSnapshot { held ?? latest }

    private var share: Decimal {
        if let chip { return chip }
        let size = snapshot.position.size
        guard let amount = typed.value, size > 0 else { return 0 }
        return amount / size
    }

    /// A typed size above the position's size is not a close (as on web).
    private var overSize: Bool { share > 1 }

    private var allowed: Bool {
        share > 0 && !overSize
            && CloseEstimate.canClose(margin: snapshot.position.margin, share: share, rules: DemoData.rules)
    }

    /// One line under the amount: what comes back, or the size that bounds it when it is not valid.
    private func caption(_ estimate: CloseEstimate) -> String {
        allowed
            ? "Back to available \(NumberFormat.dollars(estimate.cashBack))"
            : "Of the \(NumberFormat.dollars(snapshot.position.size)) size"
    }

    /// Why the amount cannot be closed, or, before anything is typed, why a chip is off.
    private var limit: String? {
        let margin = snapshot.position.margin
        let leave = "Leave at least \(NumberFormat.dollars(DemoData.rules.minimumMargin)) of margin, or close 100%."
        if overSize { return "You can close up to \(NumberFormat.dollars(snapshot.position.size))." }
        if share > 0 && !allowed { return leave }
        let chipsOff = CloseEstimate.shares.contains {
            !CloseEstimate.canClose(margin: margin, share: $0, rules: DemoData.rules)
        }
        return chipsOff ? leave : nil
    }

    var body: some View {
        let position = snapshot.position
        let estimate = snapshot.closeEstimate(share: share, rules: DemoData.rules)
        // The one result after fees (flows.md §7 v2.6): the open fee of the closed share counts too, as in history.
        let net = estimate.resultAfterFees
        VStack(spacing: Spacing.s16) {
            SheetHeader(title: "Close", close: cancel)
            ScrollIfNeeded(enabled: typeSize.isAccessibilitySize) {
                VStack(spacing: Spacing.s16) {
                    VStack(spacing: Spacing.s4) {
                        Text(
                            chip == nil && !typed.isEmpty ? typed.display : NumberFormat.dollars(position.size * share)
                        )
                        .textStyle(.wideBalance)
                        .foregroundStyle(Color.textPrimary)
                        .contentTransition(.numericText())
                        Text(caption(estimate))
                            .textStyle(allowed ? .bodyStrong : .wideCaption)
                            .foregroundStyle(allowed ? Color.textPrimary : Color.textSecondary)
                            .frame(minHeight: 22)
                            .accessibilityIdentifier("close.backToAvailable")
                    }
                    .accessibilityElement(children: .combine)
                    HStack(spacing: Spacing.s8) {
                        ForEach(CloseEstimate.shares, id: \.self) { option in
                            chip(option, position: position)
                        }
                    }
                    VStack(spacing: Spacing.s12) {
                        FigureRow(
                            label: "Result after fees", value: NumberFormat.signedDollars(net),
                            tone: net == 0 ? .textPrimary : net > 0 ? .textGain : .textLoss)
                        FigureRow(
                            label: CloseEstimate.feesLabel, value: NumberFormat.dollars(estimate.feesOpenAndClose))
                        if share < 1 {
                            FigureRow(
                                label: "Left open", value: "\(NumberFormat.dollars(estimate.remaining.margin)) margin")
                            FigureRow(
                                label: "Liquidation price",
                                value: "Still "
                                    + NumberFormat.liquidationPrice(
                                        estimate.liquidationPrice, direction: position.direction)
                            )
                        }
                    }
                    .padding(Spacing.s16)
                    .background(Color.bgRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                }
            }
            if let limit, writeLine == nil { InlineNotice(text: limit, identifier: "close.minimum") }
            if stale { WritesPausedLine() }
            if let line = writeLine {
                Text(line).textStyle(.wideCaption).foregroundStyle(Color.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("close.writeLine")
            }
            Button(writeTitle ?? (allowed ? estimate.closeTitle : "Close")) {
                let flow = write ?? WriteFlow(answer: answer, session: session)
                write = flow
                let chosen = share
                flow.submit(
                    pending: .close(
                        positionID: snapshot.position.id, share: chosen, markPrice: latest.markPrice),
                    closeSheet: { cancel() },
                    { confirm(chosen) })
            }
            .buttonStyle(PrimaryButtonStyle { held = $0 ? latest : nil })
            .disabled(!allowed || stale || write?.isBusy == true)
            .accessibilityIdentifier("close.confirm")
            Keypad(identifier: "close.key") { key in
                if chip != nil {
                    chip = nil
                    typed.clear()
                }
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
        .sheetMaterial()
        .presentationCornerRadius(Radius.sheet)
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
        case .stillChecking?: return PendingCopy.stillChecking
        default: return nil
        }
    }

    private func chip(_ option: Decimal, position: Position) -> some View {
        let selected = option == chip
        let allowed = CloseEstimate.canClose(margin: position.margin, share: option, rules: DemoData.rules)
        let title = "\(NSDecimalNumber(decimal: option * 100).intValue)%"
        return Button {
            chip = option
            typed.clear()
        } label: {
            Text(title)
                .textStyle(.labelChip)
                .foregroundStyle(selected ? Color.bgCanvas : Color.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().fill(selected ? Color.textPrimary : Color.surfaceTintStrongOpaque))
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(!allowed)
        .opacity(allowed ? 1 : 0.4)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(allowed ? "" : "It would leave less than the minimum margin")
        .accessibilityIdentifier("close.chip.\(title)")
    }
}
