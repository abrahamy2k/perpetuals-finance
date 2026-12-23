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

    /// The bottom event banner: `DOGE long liquidated at $0.2118. Its margin is lost.`
    public var bannerText: String {
        switch kind {
        case .liquidated:
            "\(base) \(direction.rawValue) liquidated at "
                + "\(NumberFormat.liquidationPrice(price, direction: direction)). Its margin is lost."
        case .takeProfit: "\(base) take profit filled at \(NumberFormat.price(price)). \(back)"
        case .stopLoss: "\(base) stop loss filled at \(NumberFormat.price(price)). \(back)"
        }
    }

    /// The Home line text before its View link: `DOGE liquidated · margin lost`.
    public var homeLineText: String {
        let back = "\(NumberFormat.dollars(returned)) back"
        switch kind {
        case .liquidated: return "\(base) liquidated \u{00B7} margin lost"
        case .takeProfit: return "\(base) take profit filled \u{00B7} \(back)"
        case .stopLoss: return "\(base) stop loss filled \u{00B7} \(back)"
        }
    }

    /// The While you were away card: the event's own sentence, or how many there were.
    public static func whileAwayText(_ events: [AwayEvent]) -> String? {
        guard let first = events.first else { return nil }
        return events.count == 1 ? first.bannerText : "\(events.count) positions closed while you were away."
    }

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
    /// After a side switch with Auto close set, on the ticket.
    public static let autoCloseCleared = "Auto close cleared."
}

/// Switching side on the ticket (flows.md §5 B, v2.5): amount, leverage and order type stay; Auto close is cleared
/// with a notice, because its prices sit on the wrong side for the other direction.
public enum TicketSide {
    public static func switched(_ ticket: OrderTicket, to side: Direction) -> (ticket: OrderTicket, notice: String?) {
        var next = ticket
        next.direction = side
        next.autoClose = .none
        return (next, ticket.autoClose.isEmpty ? nil : TicketCopy.autoCloseCleared)
    }
}

/// The signature rule's numbers (design-system.md §18.1): the DistanceMeter figure's width and weight by state,
/// stepping once per state change. The SwiftUI `DistanceFigure` maps each state to the token with these axes.
public enum MeterStyle {
    public static let stepMilliseconds = 240

    /// The axes part way through a step from one state to another, `fraction` 0 to 1 after easing: both axes move
    /// together, linearly in the eased fraction, as SwiftUI interpolates the figure's animatable axes.
    public static func interpolated(from: RiskState, to: RiskState, fraction: Double) -> (width: Double, weight: Double)
    {
        let start = axes(from)
        let end = axes(to)
        let clamped = min(max(fraction, 0), 1)
        return (
            Double(start.width) + (Double(end.width) - Double(start.width)) * clamped,
            Double(start.weight) + (Double(end.weight) - Double(start.weight)) * clamped
        )
    }

    /// The step's curve, ease out quart, the same cubic bezier as web's figure transition.
    public static let stepCurve = (x1: 0.165, y1: 0.84, x2: 0.44, y2: 1.0)

    /// The eased fraction at time fraction `t` (0 to 1) of the step, on `stepCurve`.
    public static func easedFraction(_ t: Double) -> Double {
        let x = min(max(t, 0), 1)
        let curve = stepCurve
        func bezier(_ p: Double, _ q: Double, _ u: Double) -> Double {
            3 * p * u * (1 - u) * (1 - u) + 3 * q * u * u * (1 - u) + u * u * u
        }
        // Solve the curve's x(u) = x by bisection, then read y(u).
        var low = 0.0
        var high = 1.0
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if bezier(curve.x1, curve.x2, mid) < x { low = mid } else { high = mid }
        }
        return bezier(curve.y1, curve.y2, (low + high) / 2)
    }

    public static func axes(_ state: RiskState) -> (width: Int, weight: Int) {
        switch state {
        case .safe: (125, 400)
        case .caution: (106, 520)
        case .danger: (88, 680)
        }
    }
}
