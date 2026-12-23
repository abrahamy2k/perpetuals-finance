import Foundation

/// A write whose outcome is unknown (flows.md §6, v2.5). It lives in the account, never in the sheet that sent it:
/// what its fill would take is held, the screen the copy names shows it, the same write is blocked, and it
/// resolves by its client order ID to filled, rejected or not sent.
public struct PendingWrite: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// A market or limit order (the preview's kind says which).
        case open(OrderPreview)
        /// `markPrice` is the mark when it was sent: a late fill uses that price, not the one at the answer, so the
        /// money matches the button.
        case close(positionID: String, share: Decimal, markPrice: Decimal)
        case addMargin(positionID: String, amount: Decimal)
        /// The order as it was when the cancel was sent, so it can still be named if it fills first.
        case cancel(LimitOrder)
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
        case .close(let id, _, _), .addMargin(let id, _): id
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
    /// `nil` for a close whose position had already ended: that ending was already reported.
    public let bannerText: String?
    /// The position or the order ended while the write was unknown, so the write changed nothing, whatever the answer.
    public let foundNothingLeft: Bool
    /// Filled confirms (checkmark); rejected, not sent and nothing left take the Outcome banner (info circle), 6 s.
    public var isConfirmation: Bool { outcome == .filled && !foundNothingLeft }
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

    /// `opened` is the order at the price of its answer, when that is not the one it was sent at.
    /// Resolves a pending write by its client order ID. Filled releases the hold and applies the write; rejected
    /// and not sent release it and record the outcome.
    @discardableResult
    public mutating func resolvePending(
        _ id: String, outcome: PendingOutcome, opened: OrderPreview? = nil, rules: RulesByMarket
    ) -> PendingResolution? {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return nil }
        let write = pending.remove(at: index)
        available += write.held
        if hasNothingLeft(for: write) { return resolveNothingLeft(write, outcome: outcome) }
        guard outcome == .filled else {
            recordNotCompleted(write, outcome: outcome)
            return PendingResolution(
                write: write, outcome: outcome, resultID: nil,
                bannerText: PendingCopy.resolution(write, outcome: outcome), foundNothingLeft: false)
        }
        return applyFill(write, opened: opened, rules: rules)
    }

    private mutating func applyFill(
        _ write: PendingWrite, opened: OrderPreview?, rules: RulesByMarket
    ) -> PendingResolution {
        var resultID: String?
        var text = PendingCopy.resolution(write, outcome: .filled)
        switch write.kind {
        case .open(let sent):
            let preview = opened ?? sent
            if case .limit = preview.kind { resultID = place(preview).id } else { resultID = open(preview).id }
        case .close(let positionID, let share, let markPrice):
            if let symbol = positions.first(where: { $0.id == positionID })?.marketSymbol,
                let estimate = close(
                    positionID: positionID, share: share, markPrice: markPrice, rules: rules(symbol))
            {
                text = PendingCopy.closedAfterDelay(share: estimate.share, returned: estimate.cashBack)
            }
        case .addMargin(let positionID, let amount):
            addMargin(positionID: positionID, amount: amount)
        case .cancel(let order):
            cancel(orderID: order.id)
        case .send(let quote):
            apply(quote)
        case .addFunds(let amount):
            credit(amount)
        }
        return PendingResolution(
            write: write, outcome: .filled, resultID: resultID, bannerText: text, foundNothingLeft: false)
    }

    /// Whether the position or the order the write acts on ended while its outcome was unknown.
    private func hasNothingLeft(for write: PendingWrite) -> Bool {
        switch write.kind {
        case .close(let id, _, _), .addMargin(let id, _): !positions.contains { $0.id == id }
        case .cancel(let order): !orders.contains { $0.id == order.id }
        case .open, .send, .addFunds: false
        }
    }

    /// The hold is already back. A close adds nothing, because the ending was already reported; added margin and a
    /// cancel say what happened first, and keep a row at $0.00.
    private mutating func resolveNothingLeft(_ write: PendingWrite, outcome: PendingOutcome) -> PendingResolution {
        // A limit cancelled by its fee said so when it happened: the answer to a cancel adds nothing.
        var isTold = false
        if case .cancel(let order) = write.kind { isTold = cancelledByFee.contains(order.id) }
        let text = isTold ? nil : PendingCopy.nothingLeft(write, ended: write.positionID.flatMap { closed[$0] })
        if text != nil { recordNotCompleted(write, outcome: .rejected) }
        return PendingResolution(
            write: write, outcome: outcome, resultID: nil, bannerText: text, foundNothingLeft: true)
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
            return .blocked("Your \(base) \(side) is still being checked. Wait for it.")
        }
        return .warned("Your \(base) \(side) is still being checked. If it opened, this opens another.")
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
        return "Your \(NumberFormat.dollars(amount)) send to \(quote.address.short) is still being checked. "
            + "Wait for it."
    }
}

extension DemoAccount {
    /// The history row of a write that did not go through: nothing moved.
    mutating func recordNotCompleted(_ write: PendingWrite, outcome: PendingOutcome) {
        let symbol: String? =
            switch write.kind {
            case .open(let preview): preview.marketSymbol
            case .close(let id, _, _), .addMargin(let id, _):
                positions.first { $0.id == id }?.marketSymbol ?? closed[id]?.marketSymbol
            case .cancel(let order): order.marketSymbol
            case .send, .addFunds: nil
            }
        record(.notCompleted(title: PendingCopy.notCompletedTitle(write, outcome: outcome)), symbol: symbol, amount: 0)
    }
}
