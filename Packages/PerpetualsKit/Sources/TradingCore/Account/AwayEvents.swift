import Foundation

/// A position the system closed while the person was elsewhere (flows.md §5 L, v2.5): liquidation, take profit
/// or stop loss. It is announced by a bottom event banner held until seen, and on Home by one line until View
/// or 24 hours.
public struct AwayEvent: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case liquidated
        case takeProfit
        case stopLoss
    }

    public let id: String
    public let kind: Kind
    public let marketSymbol: String
    public let direction: Direction
    public let price: Decimal
    public let returned: Decimal
    public let at: Date

    /// Seen once View is tapped, or 24 hours after it happened.
    public static let homeLineLifetime: TimeInterval = 24 * 3_600

    public init?(positionID: String, summary: ClosedSummary, at: Date) {
        switch summary.kind {
        case .liquidated: kind = .liquidated
        case .takeProfit: kind = .takeProfit
        case .stopLoss: kind = .stopLoss
        case .closed: return nil
        }
        id = positionID
        marketSymbol = summary.marketSymbol
        direction = summary.direction
        price = summary.price
        returned = summary.returned
        self.at = at
    }

    private var base: String { marketSymbol.replacingOccurrences(of: "-USD", with: "") }
    private var back: String { "\(NumberFormat.dollars(returned)) back to available." }

    /// The bottom event banner: `DOGE long was liquidated at $0.2118. $0.00 back to available.`
    public var bannerText: String {
        switch kind {
        case .liquidated:
            "\(base) \(direction.rawValue) was liquidated at "
                + "\(NumberFormat.liquidationPrice(price, direction: direction)). \(back)"
        case .takeProfit: "\(base) take profit filled at \(NumberFormat.price(price)). \(back)"
        case .stopLoss: "\(base) stop loss filled at \(NumberFormat.price(price)). \(back)"
        }
    }

    /// The Home line text before its View link: `DOGE liquidated · $0.00 back`.
    public var homeLineText: String {
        let back = "\(NumberFormat.dollars(returned)) back"
        switch kind {
        case .liquidated: return "\(base) liquidated \u{00B7} \(back)"
        case .takeProfit: return "\(base) take profit filled \u{00B7} \(back)"
        case .stopLoss: return "\(base) stop loss filled \u{00B7} \(back)"
        }
    }

    /// The While you were away card, when the app was closed.
    public var whileAwayText: String { "While the app was closed, " + bannerText }

    public func isUnseen(now: Date) -> Bool {
        now.timeIntervalSince(at) < Self.homeLineLifetime
    }
}

/// What Home's one risk slot shows (flows.md §5 L): Danger first, then an unseen away event, then Caution.
public enum HomeSlot: Hashable, Sendable {
    case risk(HomeOverview.SafetyLine)
    case away(AwayEvent)
    /// Two or more unseen events: `2 positions closed · View` opens Positions history.
    case awayCount(Int)

    public static func choose(line: HomeOverview.SafetyLine?, unseen: [AwayEvent]) -> HomeSlot? {
        if let line, line.state == .danger { return .risk(line) }
        if unseen.count >= 2 { return .awayCount(unseen.count) }
        if let event = unseen.first { return .away(event) }
        return line.map { .risk($0) }
    }

    public var text: String {
        switch self {
        case .risk(let line): "\(line.ticker) \(line.distanceText)"
        case .away(let event): event.homeLineText
        case .awayCount(let count): "\(count) positions closed"
        }
    }
}

/// Home while prices are delayed (flows.md §5 M, v2.5): the line says so and its action becomes a chevron.
public enum HomeDelayed {
    /// `DOGE 4.3% to liquidation, delayed`.
    public static func lineText(_ line: HomeOverview.SafetyLine, delayed: Bool) -> String {
        "\(line.ticker) \(line.distanceText)" + (delayed ? ", delayed" : "")
    }

    /// Delayed when a market the account uses (an open position or a resting order) is Stale, or the feed failed.
    public static func isDelayed(staleSymbols: Set<String>, feedFailed: Bool, usedSymbols: Set<String>) -> Bool {
        feedFailed || !usedSymbols.isDisjoint(with: staleSymbols)
    }

    public static func usedSymbols(_ account: DemoAccount) -> Set<String> {
        Set(account.positions.map(\.marketSymbol) + account.orders.map(\.marketSymbol))
    }

    /// The age of the oldest reading the account uses, when delayed.
    public static func age(usedSymbols: [String], readingAge: [String: Int], delayed: Bool) -> Int? {
        guard delayed else { return nil }
        return usedSymbols.compactMap { readingAge[$0] }.max()
    }

    /// The line's action: `View` in Caution, `Add margin` in Danger, a chevron while delayed.
    public static func action(state: RiskState, delayed: Bool) -> String {
        if delayed { return "chevron" }
        return state == .danger ? "Add margin" : "View"
    }

    public static let staleBanner = "Prices are delayed. Reconnecting."
    public static let errorBanner = "Prices are not updating. Check your connection."
}

extension TicketCopy {
    /// After a side switch with Auto close set (T1 notice): `Auto close cleared. Set it again for this short.`
    public static func autoCloseCleared(direction: Direction) -> String {
        "Auto close cleared. Set it again for this \(direction.rawValue)."
    }
}

/// Switching side on the ticket (flows.md §5 B, v2.5): amount, leverage and order type stay; Auto close is cleared
/// with a notice, because its prices sit on the wrong side for the other direction.
public enum TicketSide {
    public static func switched(_ ticket: OrderTicket, to side: Direction) -> (ticket: OrderTicket, notice: String?) {
        var next = ticket
        next.direction = side
        next.autoClose = .none
        return (next, ticket.autoClose.isEmpty ? nil : TicketCopy.autoCloseCleared(direction: side))
    }
}

/// The signature rule's numbers (design-system.md §18.1): the DistanceMeter figure's width and weight by state,
/// stepping once per state change. The SwiftUI `DistanceFigure` maps each state to the token with these axes.
public enum MeterStyle {
    public static let stepMilliseconds = 240

    public static func axes(_ state: RiskState) -> (width: Int, weight: Int) {
        switch state {
        case .safe: (125, 400)
        case .caution: (106, 520)
        case .danger: (88, 680)
        }
    }
}
