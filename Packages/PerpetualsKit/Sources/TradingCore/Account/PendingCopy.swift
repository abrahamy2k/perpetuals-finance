import Foundation

/// The words of the pending lifecycle (flows.md §8, v2.5).
public enum PendingCopy {
    public static let stillChecking = "Still checking. Do not place it again until this clears."
    public static let heldRow = "Held while checking"
    /// The order row while its cancel is checked: the order stays until the cancel is confirmed.
    public static let cancelLine = "Checking your cancel"

    private static func base(_ symbol: String) -> String {
        symbol.replacingOccurrences(of: "-USD", with: "")
    }

    private static func isLimit(_ preview: OrderPreview) -> Bool {
        if case .limit = preview.kind { return true }
        return false
    }

    /// Line 1 of the Pending item: `SOL-USD Long 5X`.
    public static func itemTitle(_ preview: OrderPreview) -> String {
        "\(preview.marketSymbol) \(preview.direction == .long ? "Long" : "Short") \(preview.leverage)X"
    }

    /// Line 2: `Checking this order · $70.18 held` or `Checking this limit order · $70.00 held`.
    public static func itemDetail(_ write: PendingWrite) -> String {
        if write.stillChecking { return stillChecking }
        guard case .open(let preview) = write.kind else { return "Checking" }
        let what = isLimit(preview) ? "Checking this limit order" : "Checking this order"
        return "\(what) \u{00B7} \(NumberFormat.dollars(write.held)) held"
    }

    /// The position row's third line: `Checking your 50% close` or `Checking $27.00 of margin`.
    public static func rowLine(_ write: PendingWrite) -> String? {
        switch write.kind {
        case .close(_, let share, _):
            share >= 1 ? "Checking your close" : "Checking your \(percent(share)) close"
        case .addMargin(_, let amount): "Checking \(NumberFormat.dollars(amount)) of margin"
        default: nil
        }
    }

    /// The status banner on P2 while a close or margin write is checked.
    public static func positionBanner(_ write: PendingWrite) -> String? {
        switch write.kind {
        case .close: "Checking your close. Changes to this position are paused until it clears."
        case .addMargin: "Checking your added margin. Changes to this position are paused until it clears."
        default: nil
        }
    }

    /// P2 for an order not confirmed yet: `Checking this order. It may have opened. $70.18 is held until it clears.`
    public static func orderBanner(_ write: PendingWrite) -> String {
        "Checking this order. It may have opened. \(NumberFormat.dollars(write.held)) is held until it clears."
    }

    /// Wallet activity: title, detail, value and its note.
    public static func walletItem(_ write: PendingWrite) -> PendingWalletItem? {
        switch write.kind {
        case .send(let quote):
            PendingWalletItem(
                title: "Sending USDC", detail: "To \(quote.address.short) \u{00B7} Checking",
                value: NumberFormat.signedDollars(-quote.total), note: "Held")
        case .addFunds(let amount):
            PendingWalletItem(
                title: "Adding USDC", detail: "USDC \u{00B7} Checking", value: NumberFormat.signedDollars(amount),
                note: "Pending")
        default:
            nil
        }
    }

    static func percent(_ share: Decimal) -> String {
        "\(NSDecimalNumber(decimal: (share * 100).rounded(scale: 0)).intValue)%"
    }

    static func closedAfterDelay(share: Decimal, returned: Decimal) -> String {
        let what = share >= 1 ? "Closed after a delay." : "Closed \(percent(share)) after a delay."
        return "\(what) \(NumberFormat.dollars(returned)) back to available."
    }

    /// The one bottom banner line for a resolution.
    public static func resolution(_ write: PendingWrite, outcome: PendingOutcome) -> String {
        let back = "Nothing was charged. \(NumberFormat.dollars(write.held)) back to available."
        switch write.kind {
        case .open(let preview): return openResolution(preview, outcome, back: back)
        case .close(_, let share, _): return closeResolution(share, outcome)
        case .addMargin(_, let amount):
            return pick(
                outcome, "\(NumberFormat.dollars(amount)) added after a delay.", "Margin not added. \(back)",
                "Margin not sent. \(back)")
        case .cancel(let order):
            return pick(
                outcome, "Order cancelled after a delay. \(NumberFormat.dollars(order.margin)) back to available.",
                "Not cancelled. Your order is still open.", "Cancel not sent. Your order is still open.")
        case .send(let quote):
            return pick(
                outcome, "\(NumberFormat.dollars(quote.amount)) sent after a delay.",
                "Send not accepted. \(back)", "Send not sent. \(back)")
        case .addFunds(let amount):
            return pick(
                outcome, "\(NumberFormat.dollars(amount)) added after a delay.",
                "Funds not added. Nothing was added.", "Add funds not sent. Nothing was added.")
        }
    }

    /// The banner of a write whose position or order ended first; `nil` for a close.
    static func nothingLeft(_ write: PendingWrite, ended: ClosedSummary?) -> String? {
        switch write.kind {
        case .addMargin:
            let name = ended.map { "\(base($0.marketSymbol)) \($0.direction.rawValue)" } ?? "position"
            return "Margin not added. Your \(name) ended first. \(NumberFormat.dollars(write.held)) back to available."
        case .cancel(let order):
            return "Not cancelled. Your \(base(order.marketSymbol)) limit \(order.direction.rawValue) filled first."
        case .open, .close, .send, .addFunds:
            return nil
        }
    }

    private static func pick(
        _ outcome: PendingOutcome, _ filled: String, _ rejected: String, _ notSent: String
    )
        -> String
    {
        switch outcome {
        case .filled: filled
        case .rejected: rejected
        case .notSent: notSent
        }
    }

    private static func openResolution(_ preview: OrderPreview, _ outcome: PendingOutcome, back: String) -> String {
        let limit = isLimit(preview)
        let name = "\(base(preview.marketSymbol)) \(limit ? "limit " : "")\(preview.direction.rawValue)"
        return pick(
            outcome, "\(name) \(limit ? "placed" : "opened") after a delay.", "\(name) not placed. \(back)",
            "\(name) not sent. \(back)")
    }

    private static func closeResolution(_ share: Decimal, _ outcome: PendingOutcome) -> String {
        pick(
            outcome, share >= 1 ? "Closed after a delay." : "Closed \(percent(share)) after a delay.",
            "Not closed. Your position is unchanged.", "Close not sent. Your position is unchanged.")
    }

    /// The history row title for a write that did not go through.
    static func notCompletedTitle(_ write: PendingWrite, outcome: PendingOutcome) -> String {
        let verb = outcome == .rejected ? "not placed" : "not sent"
        switch write.kind {
        case .open(let preview): return "\(preview.direction == .long ? "Long" : "Short") \(verb)"
        case .close: return outcome == .rejected ? "Close not done" : "Close not sent"
        case .addMargin: return outcome == .rejected ? "Margin not added" : "Margin not sent"
        case .cancel: return outcome == .rejected ? "Cancel not done" : "Cancel not sent"
        case .send: return outcome == .rejected ? "Send not accepted" : "Send not sent"
        case .addFunds: return "Add funds not done"
        }
    }
}

/// A pending send or add funds as Wallet activity shows it.
public struct PendingWalletItem: Hashable, Sendable {
    public let title: String
    public let detail: String
    public let value: String
    public let note: String
}
