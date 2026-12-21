import Foundation

/// A write whose outcome is unknown (flows.md §6, v2.5). It lives in the account, never in the sheet that sent it:
/// what its fill would take is held, the screen the copy names shows it, the same write is blocked, and it
/// resolves by its client order ID to filled, rejected or not sent.
public struct PendingWrite: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// A market or limit order (the preview's kind says which).
        case open(OrderPreview)
        case close(positionID: String, share: Decimal)
        case addMargin(positionID: String, amount: Decimal)
        case cancel(orderID: String, margin: Decimal)
        case send(SendQuote)
        case addFunds(amount: Decimal)
    }

    /// The client order ID: a repeat of the same request is never a second order.
    public let id: String
    public let kind: Kind
    /// What the fill would take, out of available while it is checked.
    public let held: Decimal
    public let startedAt: Date
    /// Every write is sent with an expiry 30 s after submit; after it, it can never fill.
    public let expiresAt: Date
    /// No lookup answer for 60 s (20 s in the demo): "Still checking".
    public var stillChecking = false

    public static let expiry: TimeInterval = 30

    public init(id: String, kind: Kind, startedAt: Date) {
        self.id = id
        self.kind = kind
        self.startedAt = startedAt
        expiresAt = startedAt.addingTimeInterval(Self.expiry)
        held = Self.held(kind)
    }

    /// Open: margin plus the open fee in cents. Limit: its margin. Add margin: the amount. Send: amount plus
    /// network fee. Close, cancel and add funds hold nothing.
    public static func held(_ kind: Kind) -> Decimal {
        switch kind {
        case .open(let preview):
            if case .limit = preview.kind { return preview.margin }
            return preview.margin + preview.fee.cents
        case .addMargin(_, let amount): return amount
        case .send(let quote): return quote.total
        case .close, .cancel, .addFunds: return 0
        }
    }

    /// The position a close or margin write pauses.
    public var positionID: String? {
        switch kind {
        case .close(let id, _), .addMargin(let id, _): id
        default: nil
        }
    }

    public var isOrder: Bool {
        if case .open = kind { return true }
        return false
    }

    public var isWallet: Bool {
        switch kind {
        case .send, .addFunds: true
        default: false
        }
    }
}

public enum PendingOutcome: String, Hashable, Sendable, CaseIterable {
    case filled
    case rejected
    case notSent
}

/// What a resolution did: the outcome, the position or order it made, and the one banner line.
public struct PendingResolution: Hashable, Sendable {
    public let write: PendingWrite
    public let outcome: PendingOutcome
    /// The position or order a filled open or limit made.
    public let resultID: String?
    public let bannerText: String
    /// Filled confirms (checkmark); rejected and not sent take the Outcome banner (info circle), 6 s.
    public var isConfirmation: Bool { outcome == .filled }
}

/// A new write against what is pending (flows.md §6 step 4).
public enum PendingDuplicate: Hashable, Sendable {
    /// Same market, side, order type, margin and leverage, or a write on a paused position: Review disabled.
    case blocked(String)
    /// Same market and side, another order: allowed with a warning.
    case warned(String)

    public var text: String {
        switch self {
        case .blocked(let text), .warned(let text): text
        }
    }

    public var isBlocked: Bool {
        if case .blocked = self { return true }
        return false
    }
}

extension DemoAccount {
    /// Holds what the write's fill would take and keeps the write until it resolves.
    @discardableResult
    public mutating func beginPending(
        _ kind: PendingWrite.Kind, id: String? = nil, at now: Date = Date()
    )
        -> PendingWrite
    {
        let write = PendingWrite(id: id ?? nextPendingID(), kind: kind, startedAt: now)
        available -= write.held
        pending.append(write)
        return write
    }

    /// The lookups got no answer: the item reads Still checking and the hold stays.
    public mutating func markStillChecking(_ id: String) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        pending[index].stillChecking = true
    }

    /// Resolves a pending write by its client order ID. Filled releases the hold and applies the write; rejected
    /// and not sent release it and record the outcome. `markPrice` is the close price for a close.
    @discardableResult
    public mutating func resolvePending(
        _ id: String, outcome: PendingOutcome, markPrice: Decimal? = nil, rules: TradingRules = DemoData.rules
    ) -> PendingResolution? {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return nil }
        let write = pending.remove(at: index)
        available += write.held
        var resultID: String?
        var text = PendingCopy.resolution(write, outcome: outcome)
        if outcome == .filled {
            switch write.kind {
            case .open(let preview):
                if case .limit = preview.kind { resultID = place(preview).id } else { resultID = open(preview).id }
            case .close(let positionID, let share):
                let position = positions.first { $0.id == positionID }
                if let mark = markPrice, let position,
                    let estimate = close(positionID: positionID, share: share, markPrice: mark, rules: rules)
                {
                    let returned = (position.margin * estimate.share + estimate.netPnL).cents
                    text = PendingCopy.closedAfterDelay(share: estimate.share, returned: returned)
                }
            case .addMargin(let positionID, let amount):
                addMargin(positionID: positionID, amount: amount)
            case .cancel(let orderID, _):
                cancel(orderID: orderID)
            case .send(let quote):
                sendConfirmed(quote)
            case .addFunds(let amount):
                credit(amount)
            }
        } else {
            recordNotCompleted(write, outcome: outcome)
        }
        return PendingResolution(write: write, outcome: outcome, resultID: resultID, bannerText: text)
    }

    /// A new order against the pending ones: the same order is blocked, another in the same market and side warned.
    public func pendingDuplicate(of preview: OrderPreview) -> PendingDuplicate? {
        let base = preview.marketSymbol.replacingOccurrences(of: "-USD", with: "")
        let side = preview.direction.rawValue
        let same = pending.compactMap { write -> OrderPreview? in
            if case .open(let other) = write.kind, other.marketSymbol == preview.marketSymbol,
                other.direction == preview.direction
            {
                return other
            }
            return nil
        }
        guard !same.isEmpty else { return nil }
        let isLimit: (OrderPreview) -> Bool = { if case .limit = $0.kind { true } else { false } }
        if same.contains(where: {
            isLimit($0) == isLimit(preview) && $0.margin == preview.margin && $0.leverage == preview.leverage
        }) {
            return .blocked("A \(base) \(side) like this one is still being checked. Wait until it clears.")
        }
        return .warned("A \(base) \(side) is still being checked. If it opened, this opens another position.")
    }

    /// Any write on a position with a pending close or margin is blocked until it clears.
    public func isPaused(positionID: String) -> Bool {
        pending.contains { $0.positionID == positionID }
    }

    /// The same amount to the same address is blocked while a send is pending.
    public func pendingSendDuplicate(amount: Decimal, address: ArbitrumAddress) -> String? {
        let match = pending.lazy.compactMap { write -> SendQuote? in
            if case .send(let quote) = write.kind, quote.amount == amount,
                quote.address.text.lowercased() == address.text.lowercased()
            {
                return quote
            }
            return nil
        }
        .first
        guard let quote = match else { return nil }
        // The notice names the address as it was sent.
        return "A \(NumberFormat.dollars(amount)) send to \(quote.address.short) is still being checked. "
            + "Wait until it clears."
    }
}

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
        case .close(_, let share):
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
        case .close(_, let share): return closeResolution(share, outcome)
        case .addMargin(_, let amount):
            return pick(
                outcome, "\(NumberFormat.dollars(amount)) added after a delay.", "Margin not added. \(back)",
                "Margin not sent. \(back)")
        case .cancel(_, let margin):
            return pick(
                outcome, "Order cancelled after a delay. \(NumberFormat.dollars(margin)) back to available.",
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

extension DemoAccount {
    /// A send confirmed after a delay: amount and fee leave available now, whatever moved meanwhile.
    mutating func sendConfirmed(_ quote: SendQuote) {
        available -= quote.total.cents
        record(.sent(to: quote.address.text), symbol: nil, amount: -quote.total)
    }

    /// The history row of a write that did not go through: nothing moved.
    mutating func recordNotCompleted(_ write: PendingWrite, outcome: PendingOutcome) {
        let symbol: String? =
            switch write.kind {
            case .open(let preview): preview.marketSymbol
            case .close(let id, _), .addMargin(let id, _): positions.first { $0.id == id }?.marketSymbol
            case .cancel(let id, _): orders.first { $0.id == id }?.marketSymbol
            case .send, .addFunds: nil
            }
        record(.notCompleted(title: PendingCopy.notCompletedTitle(write, outcome: outcome)), symbol: symbol, amount: 0)
    }
}
