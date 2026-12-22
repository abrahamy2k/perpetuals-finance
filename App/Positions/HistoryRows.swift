import DesignSystem
import SwiftUI
import TradingCore

/// A history row: what happened, the market, and the dollar effect. A result is in gain or loss colour; money that only
/// moved is neutral.
struct HistoryRowView: View {
    let entry: ActivityEntry

    var body: some View {
        LedgerRowView(
            symbol: entry.marketSymbol,
            row: LedgerRow(
                title: ActivityText.title(entry), detail: "", value: ActivityText.amount(entry), note: entry.note
            ),
            entry: entry,
            valueColor: entry.isGain.map { $0 ? .textGain : .textLoss } ?? .textPrimary
        )
    }
}

/// A history or cash row: mark, title and detail with its time, then the value and its note.
struct LedgerRowView: View {
    let symbol: String?
    let row: LedgerRow
    let entry: ActivityEntry
    /// Wallet rows use the row's own detail; history rows build theirs with market, leverage and time.
    var usesRowDetail = false
    /// Neutral on Wallet rows.
    var valueColor = Color.textPrimary

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize { stacked } else { twoColumns }
    }

    /// Cash rows lead with the USDC mark, the only collateral.
    private var mark: some View { CoinMark(ticker: symbol.map(base) ?? "USDC") }

    /// At accessibility sizes both columns do not fit: everything reads down one, the value on its own line.
    private var stacked: some View {
        HStack(alignment: .top, spacing: Spacing.s12) {
            mark
            VStack(alignment: .leading, spacing: Spacing.s2) {
                Text(row.title).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(place)
                        if let time = time(now: context.date) { Text(time) }
                    }
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondary)
                }
                Text(row.value).textStyle(.widePrice).foregroundStyle(valueColor).amountLine()
                if let note = row.note {
                    Text(note).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var twoColumns: some View {
        HStack(alignment: .top, spacing: Spacing.s8) {
            mark
            VStack(alignment: .leading, spacing: Spacing.s2) {
                // The event word comes first and is never truncated; it wraps if needed (flows.md §7).
                Text(row.title).textStyle(.wideCardTitle).foregroundStyle(Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                // "{market} {leverage} · {time}": the market part truncates first, the time is never cut (v2.3).
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    HStack(spacing: 0) {
                        // The market name truncates first; the leverage and the time always stay whole.
                        Text(placeParts.name).lineLimit(1).truncationMode(.tail)
                        if let leverage = placeParts.leverage {
                            Text(" " + leverage).lineLimit(1).fixedSize().layoutPriority(1)
                        }
                        if let time = time(now: context.date) {
                            Text(" \u{00B7} " + time).lineLimit(1).fixedSize().layoutPriority(1)
                        }
                    }
                    .textStyle(.wideCaption)
                    .foregroundStyle(Color.textSecondary)
                }
            }
            // The text takes all the room up to 8 pt from the value, so "ETH-USD 10X · 1d ago" stays whole at 402 pt.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Spacing.s4)
            .layoutPriority(1)
            VStack(alignment: .trailing, spacing: Spacing.s2) {
                Text(row.value).textStyle(.widePrice).foregroundStyle(valueColor)
                if let note = row.note {
                    Text(note).textStyle(.wideCaption).foregroundStyle(Color.textSecondary)
                }
            }
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private var place: String {
        usesRowDetail ? row.detail : ActivityText.place(entry)
    }

    /// `ETH-USD 10X` split into `ETH-USD` and `10X`.
    private var placeParts: (name: String, leverage: String?) {
        let text = place
        guard let space = text.lastIndex(of: " ") else { return (text, nil) }
        let last = text[text.index(after: space)...]
        guard last.hasSuffix("X"), last.dropLast().allSatisfy(\.isNumber), last.count > 1 else { return (text, nil) }
        return (String(text[..<space]), String(last))
    }

    private func time(now: Date) -> String? {
        entry.at.map { RelativeTime.text($0, now: now) }
    }
}
