import Foundation

/// The Positions list: open positions riskiest first, as calm text rows.
public struct PositionRow: Identifiable, Hashable, Sendable {
    public let id: String
    public let ticker: String
    public let symbol: String
    /// `Long 10X`.
    public let sideText: String
    public let pnlText: String
    public let returnText: String
    public let isGain: Bool?
    public let distanceText: String
    public let liquidationText: String?
    /// `at $0.2118`, the price half of line two.
    public let priceText: String?
    public let state: RiskState

    public init(snapshot: PositionSnapshot, baseAsset: String) {
        let position = snapshot.position
        id = position.id
        ticker = baseAsset
        symbol = position.marketSymbol
        sideText =
            (position.direction == .long ? "Long" : "Short") + " "
            + NumberFormat.effectiveLeverage(snapshot.effectiveLeverage)
        let pnl = snapshot.unrealisedPnL.cents
        pnlText = NumberFormat.signedDollars(pnl)
        returnText = NumberFormat.signedPercent(snapshot.returnOnMargin)
        isGain = pnl == 0 ? nil : pnl > 0
        distanceText = NumberFormat.distancePercent(
            snapshot.risk.distanceToLiquidation, liquidation: snapshot.liquidationPrice)
        liquidationText =
            NumberFormat.liquidationLine(snapshot.liquidationPrice, direction: position.direction)
        priceText =
            snapshot.liquidationPrice > 0
            ? "at " + NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: position.direction) : nil
        state = snapshot.assessment.state
        stateWord = snapshot.assessment.label
        rowLabel = snapshot.assessment.rowLabel
    }

    /// The full label, `Caution · under 5% to liquidation` or `Danger`, nothing at Safe. VoiceOver reads this one.
    public let stateWord: String?
    /// The short label the row shows: `Caution · under 5%`, `Caution · over half lost` or `Danger`.
    public let rowLabel: String?

    /// Line two as one string: `4.3% to liquidation at $0.2118 · Caution · under 5%`.
    public var rowLine: String {
        distanceLine + (rowLabel.map { " \u{00B7} \($0)" } ?? "")
    }

    /// `19.9% to liquidation at $45.89`.
    public var distanceLine: String {
        "\(distanceText) to liquidation" + (priceText.map { " " + $0 } ?? "")
    }

    /// The list's summary line: `3 open · Unrealised −$78.39, before fees`.
    public static func summary(_ snapshots: [PositionSnapshot]) -> String {
        summaryLines(snapshots).joined(separator: " ")
    }

    /// The same in two lines, for when it does not fit in one: the value goes under its name, so the amount is never
    /// parted from its sign.
    public static func summaryLines(_ snapshots: [PositionSnapshot]) -> [String] {
        let pnl = snapshots.reduce(Decimal(0)) { $0 + $1.unrealisedPnL.cents }
        return [
            "\(snapshots.count) open \u{00B7} Unrealised", "\(NumberFormat.signedDollars(pnl)), before fees",
        ]
    }
}
