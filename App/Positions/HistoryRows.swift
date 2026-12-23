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

    /// The value to the right of the event, or under it at accessibility sizes, where the event would break mid word.
    private var headLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.s12))
    }

    var body: some View {
        HStack(spacing: Spacing.s12) {
            // Cash rows lead with the USDC mark, the only collateral.
            CoinMark(ticker: symbol.map(base) ?? "USDC")
            VStack(alignment: .leading, spacing: 0) {
                headLayout {
                    // The event word comes first and is never truncated; it wraps if needed (flows.md §7).
                    Text(row.title).foregroundStyle(Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(row.value).monospacedDigit().foregroundStyle(valueColor).fixedSize()
                }
                .textStyle(.wideLabel)
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    // One line. The note gives way first, and whole; then the market does. The time is never cut.
                    // At accessibility sizes nothing gives way: it wraps.
                    if typeSize.isAccessibilitySize {
                        Text(
                            [place, time(now: context.date), row.note].compactMap(\.self).joined(
                                separator: " \u{00B7} ")
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ViewThatFits(in: .horizontal) {
                            if let note = row.note {
                                HStack(spacing: Spacing.s12) {
                                    detail(now: context.date).fixedSize()
                                    Spacer(minLength: 0)
                                    Text(note).fixedSize()
                                }
                            }
                            detail(now: context.date)
                        }
                        .lineLimit(1)
                    }
                }
                .textStyle(.wideCaption)
                .foregroundStyle(Color.textSecondaryStrong)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isStaticText)
    }

    private func detail(now: Date) -> some View {
        HStack(spacing: 0) {
            // The market name truncates first; the leverage and the time always stay whole.
            Text(placeParts.name).truncationMode(.tail)
            if let leverage = placeParts.leverage {
                Text(" " + leverage).fixedSize().layoutPriority(1)
            }
            if let time = time(now: now) {
                Text(" \u{00B7} " + time).fixedSize().layoutPriority(1)
            }
        }
    }

    private var spoken: String {
        [row.title, place, time(now: .now), row.value, row.note].compactMap(\.self).filter { !$0.isEmpty }
            .joined(separator: ", ")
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
