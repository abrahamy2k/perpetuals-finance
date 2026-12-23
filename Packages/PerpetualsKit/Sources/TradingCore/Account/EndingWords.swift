import Foundation

/// What every ending says: its title, one figure with the two lines beside it, and the rows under them.
public struct EndingWords: Hashable, Sendable {
    public enum Tone: Hashable, Sendable {
        case gain
        case loss
        case plain
        /// An amount that did not leave.
        case quiet
    }

    public struct Row: Hashable, Sendable {
        public let label: String
        public let value: String

        public init(_ label: String, _ value: String) {
            self.label = label
            self.value = value
        }
    }

    public let title: String
    public var figure = ""
    public var tone = Tone.plain
    public var lines: [String] = []
    public let rows: [Row]
    /// Under the rows, or in their place.
    public var notes: [String] = []

    /// The figure and its lines, as they are said after the title.
    public var spoken: String { ([figure] + [lines.joined(separator: " ")]).joined(separator: ", ") }
}

extension ClosedSummary {
    /// How a position ended, as its last screen tells it.
    public var words: EndingWords {
        let asset = marketSymbol.replacingOccurrences(of: "-USD", with: "")
        if kind == .liquidated {
            return EndingWords(
                title: "\(asset) \(direction.rawValue) liquidated", figure: NumberFormat.signedDollars(-margin),
                tone: .loss, lines: ["margin", "lost"],
                rows: [.init("Liquidation price", NumberFormat.liquidationPrice(price, direction: direction))],
                notes: (whileDelayed ? ["It happened while prices were delayed."] : [])
                    + ["Your other funds were not affected."]
            )
        }
        let title =
            switch kind {
            case .takeProfit: "\(asset) take profit filled"
            case .stopLoss: "\(asset) stop loss filled"
            default: "\(direction == .long ? "Long" : "Short") \(asset) closed"
            }
        let shown = result.cents
        return EndingWords(
            title: title, figure: NumberFormat.signedDollars(shown),
            tone: shown == 0 ? .plain : shown > 0 ? .gain : .loss, lines: ["result", "after fees"],
            rows: (kind == .closed ? [] : [.init("Price", NumberFormat.price(price))]) + [
                .init("Back to available", NumberFormat.dollars(returned)),
                .init("Margin", NumberFormat.dollars(margin)),
            ]
        )
    }
}

extension SendOutcome {
    /// How a send ended. Only one that was sent has figures to show.
    public func words(_ quote: SendQuote, available: Decimal) -> EndingWords {
        EndingWords(
            title: title, figure: NumberFormat.dollars(quote.amount), tone: canRetry ? .quiet : .plain,
            lines: ["to", quote.address.short],
            rows: self == .sent
                ? [
                    .init("Network fee", NumberFormat.dollars(quote.fee)),
                    .init("Total", NumberFormat.dollars(quote.total)),
                    .init("Available", NumberFormat.dollars(available)),
                ] : [],
            notes: note.map { [$0] } ?? []
        )
    }
}

extension OrderOutcome {
    /// What an order did. One that opened shows its distance in place of a figure; a limit, the price that opens it.
    public var words: EndingWords {
        let order = preview
        let asset = order.marketSymbol.replacingOccurrences(of: "-USD", with: "")
        let size = EndingWords.Row("Size", NumberFormat.dollars(order.size))
        let margin = EndingWords.Row("Margin", NumberFormat.dollars(order.margin))
        let fee = NumberFormat.dollars(order.fee)
        guard isLimit else {
            return EndingWords(
                title: TicketCopy.resultTitle(self),
                rows: [size, margin, .init("Entry price", NumberFormat.price(order.entryPrice)), .init("Fee", fee)])
        }
        let liquidation = NumberFormat.liquidationPrice(order.liquidationPrice, direction: order.direction)
        return EndingWords(
            title: "\(asset) limit \(order.direction.rawValue) placed", figure: NumberFormat.price(order.entryPrice),
            lines: ["opens", "if reached"],
            rows: [size, margin, .init("Liquidation price", liquidation), .init("Fee when it opens", fee)])
    }
}
