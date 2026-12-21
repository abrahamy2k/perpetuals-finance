import Foundation

/// The P2 chart's references (flows.md §5 N, v2.6): a domain widened to the entry and, when it is within 10% of
/// the mark, the liquidation price, padded 8% of the span; "nice" gridlines; and an edge label when liquidation
/// is too far to plot without crushing the scale.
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
        let distance = mark > 0 ? abs(mark - liquidation) / mark : 1
        liquidationInside = distance <= Self.plotLiquidationWithin
        var bottom = min(low, entry)
        var top = max(high, entry)
        if liquidationInside {
            bottom = min(bottom, liquidation)
            top = max(top, liquidation)
        }
        let pad = (top - bottom) * Self.padding
        domainLow = bottom - pad
        domainHigh = top + pad
        gridlines = Self.gridlines(low: domainLow, high: domainHigh)
        edgeLabel =
            liquidationInside
            ? nil
            : "Liquidation \(NumberFormat.liquidationPrice(liquidation, direction: direction)) \u{00B7} "
                + "\(NumberFormat.riskPercent(distance)) \(direction == .long ? "below" : "above")"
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

/// The demo shell's context panel (flows.md §5 P): the riskiest open position, its figure at its state width and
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
        figure = NumberFormat.riskPercent(riskiest.risk.distanceToLiquidation)
        state = riskiest.assessment.state
        label = riskiest.assessment.label ?? (riskiest.assessment.state == .safe ? "Safe" : nil)
    }
}
