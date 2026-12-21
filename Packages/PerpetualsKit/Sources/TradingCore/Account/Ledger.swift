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
        case .deposit: "To available"
        case .sent: "Incl. \(NumberFormat.dollars(SendRules.networkFee)) fee"
        case .marginAdded: "To position"
        case .liquidated: "Margin lost"
        case .limitPlaced: "Margin reserved"
        case .orderCancelled: "Back to available"
        case .funding, .notCompleted: nil
        }
    }

    /// The row as Wallet's USDC activity shows it, or `nil` when it did not move available.
    public var cash: LedgerRow? {
        let symbol = marketSymbol ?? ""
        switch kind {
        case .opened(let direction, let leverage, _, _):
            return LedgerRow(
                title: "Opened \(base) \(direction.rawValue)", detail: "\(symbol) \(leverage)X",
                value: NumberFormat.signedDollars(-amount), note: "From available"
            )
        case .closed(_, let leverage, let margin, _, _):
            return LedgerRow(
                title: "Margin and result returned", detail: "\(symbol) \(leverage)X",
                value: NumberFormat.signedDollars(margin + amount), note: "After fees"
            )
        case .autoClosed(_, _, let leverage, let margin):
            return LedgerRow(
                title: "Margin and result returned", detail: "\(symbol) \(leverage)X",
                value: NumberFormat.signedDollars((margin + amount).cents), note: "After fees"
            )
        case .deposit:
            return LedgerRow(
                title: "Add funds", detail: "USDC", value: NumberFormat.signedDollars(amount), note: "To available"
            )
        case .sent(let address):
            return LedgerRow(
                title: "Sent USDC", detail: "To " + (ArbitrumAddress(address)?.short ?? address),
                value: NumberFormat.signedDollars(amount),
                note: "Incl. \(NumberFormat.dollars(SendRules.networkFee)) fee"
            )
        case .marginAdded(_, let leverage):
            return LedgerRow(
                title: "Margin added", detail: "\(symbol) \(leverage)X",
                value: NumberFormat.signedDollars(-amount), note: "From available"
            )
        case .limitPlaced, .orderCancelled, .stopLoss, .funding, .liquidated, .notCompleted:
            return nil
        }
    }
}
