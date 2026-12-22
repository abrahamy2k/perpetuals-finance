import Foundation

/// How history rows read (flows.md §7 and §8). Positions history lists every row with its secondary
/// line; Wallet's USDC activity lists only the rows that moved available, as cash.
public struct LedgerRow: Hashable, Sendable {
    public let title: String
    public let detail: String
    public let value: String
    public let note: String?

    public init(title: String, detail: String, value: String, note: String?) {
        self.title = title
        self.detail = detail
        self.value = value
        self.note = note
    }
}

extension ActivityEntry {
    private var base: String { (marketSymbol ?? "").replacingOccurrences(of: "-USD", with: "") }

    /// Right column, bottom line on Positions history: `Margin $70.00`, `After fees`, `To available`.
    public var note: String? {
        switch kind {
        case .opened: "Margin \(NumberFormat.dollars(amount))"
        case .closed, .stopLoss, .autoClosed: "After fees"
        case .deposit, .reward: "To available"
        case .sent: "Incl. \(NumberFormat.dollars(SendRules.networkFee)) fee"
        case .marginAdded: "To position"
        case .liquidated: "Margin lost"
        case .limitPlaced: "Margin reserved"
        case .orderCancelled: "Back to available"
        case .funding: cashMove?.note
        case .notCompleted: nil
        }
    }

    /// Whether the row is a result, and which way: closes, triggers, liquidations and funding. `nil` when it is zero or
    /// when money only moved (opens, orders, margin, funds, sends, rewards), which reads in neutral text.
    public var isGain: Bool? {
        switch kind {
        case .closed, .stopLoss, .autoClosed, .liquidated, .funding: amount == 0 ? nil : amount > 0
        default: nil
        }
    }

    /// The row as Wallet's USDC activity shows it, or `nil` when it did not move available. The amount is the
    /// change in available (flows.md §8 v2.6), so the rows add up to available.
    public var cash: LedgerRow? {
        let detail: String =
            if case .sent(let address) = kind {
                "To " + (ArbitrumAddress(address)?.short ?? address)
            } else {
                ActivityEntry.placeText(self)
            }
        if let move = cashMove {
            return LedgerRow(
                title: move.title, detail: detail, value: NumberFormat.signedDollars(move.amount), note: move.note)
        }
        switch kind {
        case .deposit:
            return LedgerRow(
                title: "Add funds", detail: "USDC", value: NumberFormat.signedDollars(amount), note: "To available")
        case .sent:
            return LedgerRow(
                title: "Sent USDC", detail: detail, value: NumberFormat.signedDollars(amount),
                note: CashMove.fee(SendRules.networkFee))
        default:
            return nil
        }
    }

    /// `SOL-USD 5X`, `ETH-USD`, `USDC`: the market and leverage of the row.
    static func placeText(_ entry: ActivityEntry) -> String {
        let leverage: Int? =
            switch entry.kind {
            case .opened(_, let leverage, _, _), .closed(_, let leverage, _, _, _), .stopLoss(_, let leverage, _, _, _),
                .marginAdded(_, let leverage), .liquidated(_, let leverage), .autoClosed(_, _, let leverage, _),
                .limitPlaced(_, let leverage), .orderCancelled(_, let leverage):
                leverage
            default: nil
            }
        return (entry.marketSymbol ?? "USDC") + (leverage.map { " \($0)X" } ?? "")
    }
}
