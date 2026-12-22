import DesignSystem
import SwiftUI
import TradingCore

/// Row / Pending (design-system.md §18.4): two text lines, no glyph, no meter, no colour.
struct PendingRowView: View {
    let write: PendingWrite

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
                    title
                    Spacer(minLength: Spacing.s4)
                    status
                }
                VStack(alignment: .leading, spacing: Spacing.s2) {
                    title
                    status
                }
            }
            Text(PendingCopy.itemDetail(write))
                .textStyle(.wideLabel)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgRaised.opacity(0.8), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var title: some View {
        if case .open(let preview) = write.kind {
            Text(PendingCopy.itemTitle(preview)).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
        }
    }

    private var status: some View {
        Text("Pending").textStyle(.wideLabel).foregroundStyle(Color.textSecondary)
    }

    /// `SOL long 5X, pending. Checking this order, $70.18 held.`
    private var accessibilityText: String {
        guard case .open(let preview) = write.kind else { return "Pending." }
        let base = preview.marketSymbol.replacingOccurrences(of: "-USD", with: "")
        return "\(base) \(preview.direction.rawValue) \(preview.leverage)X, pending. "
            + PendingCopy.itemDetail(write).replacingOccurrences(of: " \u{00B7}", with: ",") + "."
    }
}

/// A pending limit order with Cancel. Its margin is reserved from available until it fills or is cancelled.
struct OrderRowView: View {
    let order: LimitOrder
    /// Set while a cancel of this order is being checked: the order stays until it is confirmed.
    var checkingCancel = false
    let cancel: () -> Void

    @State private var confirming = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Cancel goes under the text at accessibility sizes, so the prices keep the whole width.
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Spacing.s12))
        layout {
            HStack(spacing: Spacing.s12) {
                CoinMark(ticker: base(order.marketSymbol))
                VStack(alignment: .leading, spacing: Spacing.s2) {
                    Text(order.title).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                    Text(checkingCancel ? PendingCopy.cancelLine : order.detail)
                        .textStyle(.wideCaption)
                        .foregroundStyle(Color.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.s8) }
            TextLink(title: "Cancel", identifier: "positions.order.cancel") { confirming = true }
                .disabled(checkingCancel)
                .accessibilityLabel("Cancel \(order.title)")
        }
        .alert("Cancel this order?", isPresented: $confirming) {
            Button("Cancel order", role: .destructive, action: cancel)
            Button("Keep", role: .cancel) {}
        } message: {
            Text("\(NumberFormat.dollars(order.margin)) margin returns to available.")
        }
    }
}
