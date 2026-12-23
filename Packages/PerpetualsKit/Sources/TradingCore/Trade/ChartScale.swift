import Foundation

/// The references of a position's chart: a domain widened to the entry and, when it is within 10% of
/// the mark, the liquidation price, padded 8% of the span; "nice" gridlines; and an edge label when liquidation
/// is too far to plot without crushing the scale. A long at 1X has neither line nor label.
public struct ChartScale: Hashable, Sendable {
    public let domainLow: Decimal
    public let domainHigh: Decimal
    public let gridlines: [Decimal]
    /// The liquidation line is drawn inside the plot.
    public let liquidationInside: Bool
    /// `Liquidation $146.84 · 21.4% below`, pinned to the plot edge on its side when off the plot.
    public let edgeLabel: String?

    /// Liquidation within this fraction of the mark is plotted.
    public static let plotLiquidationWithin = Decimal.exact("0.10")
    public static let padding = Decimal.exact("0.08")

    public init(
        low: Decimal, high: Decimal, entry: Decimal, liquidation: Decimal, mark: Decimal, direction: Direction
    ) {
        let distance = mark > 0 ? Decimal.settled(abs(mark - liquidation) / mark) : 1
        var inside = distance <= Self.plotLiquidationWithin
        var (bottom, top) = Self.domain(low: low, high: high, entry: entry, liquidation: inside ? liquidation : nil)
        // Entry and a plotted liquidation closer than a label and its gap: liquidation goes to the edge label.
        if inside, abs(entry - liquidation) < (top - bottom) * Self.labelReserve {
            inside = false
            (bottom, top) = Self.domain(low: low, high: high, entry: entry, liquidation: nil)
        }
        // The edge label gets its own band on liquidation's side, so no line runs through it: a quarter of the
        // span is added there, a fifth of the plot (32 pt of 160, more than a 14 pt label plus 8).
        if !inside, liquidation > 0 {
            let band = (top - bottom) / 4
            if direction == .long { bottom -= band } else { top += band }
        }
        liquidationInside = inside
        domainLow = bottom
        domainHigh = top
        gridlines = Self.gridlines(low: domainLow, high: domainHigh)
        edgeLabel =
            inside || liquidation <= 0
            ? nil
            : "Liquidation \(NumberFormat.liquidationPrice(liquidation, direction: direction)) \u{00B7} "
                + "\(NumberFormat.riskPercent(distance)) \(direction == .long ? "below" : "above")"
    }

    /// One label height plus 8 pt, as a share of the plot's span: 22 pt of 160, rounded up to a fifth.
    public static let labelReserve = Decimal.exact("0.2")

    private static func domain(
        low: Decimal, high: Decimal, entry: Decimal, liquidation: Decimal?
    ) -> (Decimal, Decimal) {
        var bottom = min(low, entry)
        var top = max(high, entry)
        if let liquidation {
            bottom = min(bottom, liquidation)
            top = max(top, liquidation)
        }
        let pad = (top - bottom) * Self.padding
        return (bottom - pad, top + pad)
    }

    /// The largest step of 1, 2, 2.5 or 5 × 10ⁿ that gives at least 3 lines inside the domain, at most 5.
    static func gridlines(low: Decimal, high: Decimal) -> [Decimal] {
        guard high > low else { return [] }
        let span = NSDecimalNumber(decimal: high - low).doubleValue
        let top = Int(floor(log10(span)))
        var steps: [Decimal] = []
        for exponent in stride(from: top, through: top - 2, by: -1) {
            let scale = exponent >= 0 ? pow(Decimal(10), exponent) : 1 / pow(Decimal(10), -exponent)
            steps += [5, Decimal.exact("2.5"), 2, 1].map { $0 * scale }
        }
        for step in steps {
            let lines = Self.lines(low: low, high: high, step: step)
            if lines.count >= 3 && lines.count <= 5 { return lines }
        }
        return []
    }

    private static func lines(low: Decimal, high: Decimal, step: Decimal) -> [Decimal] {
        var first = NSDecimalNumber(decimal: low / step).doubleValue.rounded(.up)
        var result: [Decimal] = []
        while Decimal(first) * step <= high, result.count <= 6 {
            result.append(Decimal(first) * step)
            first += 1
        }
        return result
    }
}

/// The demo shell's context panel: the riskiest open position, its figure at its state width and
/// its full label. Web draws it at 1440; the core answers the same question on both builds.
public struct ContextPanelReading: Hashable, Sendable {
    public let positionID: String
    /// `DOGE long`.
    public let title: String
    public let figure: String
    public let state: RiskState
    public let label: String?

    public static let empty = "No open positions."

    public init?(_ snapshots: [PositionSnapshot]) {
        guard let riskiest = snapshots.sortedByRisk().first else { return nil }
        positionID = riskiest.position.id
        title =
            riskiest.position.marketSymbol.replacingOccurrences(of: "-USD", with: "") + " "
            + riskiest.position.direction.rawValue
        figure = NumberFormat.distancePercent(
            riskiest.risk.distanceToLiquidation, liquidation: riskiest.liquidationPrice)
        state = riskiest.assessment.state
        label = riskiest.assessment.label ?? (riskiest.assessment.state == .safe ? "Safe" : nil)
    }
}
