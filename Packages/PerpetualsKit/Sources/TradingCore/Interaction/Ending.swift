import Foundation

/// How something ends: a title, one figure with the two lines beside it, and rows. One layout says all of them, so what
/// changes from one to another is only here.
public struct Ending: Hashable, Sendable {
    public enum Tone: Hashable, Sendable {
        case gain
        case loss
        case plain
        /// Money that did not leave.
        case quiet
    }

    public struct Row: Hashable, Sendable, Identifiable {
        public let name: String
        public let value: String
        public var id: String { name }

        public init(_ name: String, _ value: String) {
            self.name = name
            self.value = value
        }
    }

    public let title: String
    public let figure: String
    public let tone: Tone
    public let lines: [String]
    public let rows: [Row]
    /// Under the rows, or in their place.
    public var notes: [String] = []

    /// The figure and its two lines as one phrase: `−$20.88, result after fees`.
    public var spoken: String { figure + ", " + lines.joined(separator: " ") }

    /// How a position ended. The title names the coin, because the bar that showed it is not there.
    public init(_ closed: ClosedSummary) {
        let coin = closed.marketSymbol.replacingOccurrences(of: "-USD", with: "")
        guard closed.kind != .liquidated else {
            title = "\(coin) \(closed.direction.rawValue) liquidated"
            figure = NumberFormat.signedDollars(-closed.margin)
            tone = .loss
            lines = ["margin", "lost"]
            let price = NumberFormat.liquidationPrice(closed.price, direction: closed.direction)
            rows = [Row("Liquidation price", price)]
            notes =
                (closed.whileDelayed ? ["It happened while prices were delayed."] : [])
                + ["Your other funds were not affected."]
            return
        }
        title =
            switch closed.kind {
            case .takeProfit: "\(coin) take profit filled"
            case .stopLoss: "\(coin) stop loss filled"
            case .closed, .liquidated: "\(closed.direction == .long ? "Long" : "Short") \(coin) closed"
            }
        figure = NumberFormat.signedDollars(closed.result)
        tone = closed.result == 0 ? .plain : (closed.result > 0 ? .gain : .loss)
        lines = ["result", "after fees"]
        rows =
            (closed.kind == .closed ? [] : [Row("Price", NumberFormat.price(closed.price))]) + [
                Row("Back to available", NumberFormat.dollars(closed.returned)),
                Row("Margin", NumberFormat.dollars(closed.margin)),
            ]
    }

    /// A limit that waits: nothing has opened, so the price that opens it is the figure.
    public init(placed limit: OrderPreview) {
        title = TicketCopy.resultTitle(.limitOrderPlaced(limit))
        figure = NumberFormat.price(limit.entryPrice)
        tone = .plain
        lines = ["opens", "if reached"]
        rows = [
            Row("Size", NumberFormat.dollars(limit.size)),
            Row("Margin", NumberFormat.dollars(limit.margin)),
            Row(
                "Liquidation price", NumberFormat.liquidationPrice(limit.liquidationPrice, direction: limit.direction)),
            Row("Fee when it opens", NumberFormat.dollars(limit.fee)),
        ]
    }

    /// A send, whatever became of it. An amount that did not leave is quiet; one that may have is not.
    public init(_ outcome: SendOutcome, _ quote: SendQuote, available: Decimal) {
        title = outcome.title
        figure = NumberFormat.dollars(quote.amount)
        tone = outcome.canRetry ? .quiet : .plain
        lines = ["to", quote.address.short]
        guard outcome == .sent else {
            rows = []
            notes = outcome.body.map { [$0] } ?? []
            return
        }
        rows = [
            Row("Network fee", NumberFormat.dollars(quote.fee)), Row("Total", NumberFormat.dollars(quote.total)),
            Row("Available", NumberFormat.dollars(available)),
        ]
    }
}
