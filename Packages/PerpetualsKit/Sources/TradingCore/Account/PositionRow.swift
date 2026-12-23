import Foundation

/// The Positions list (P1): open positions riskiest first, as calm text rows.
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
    public let liquidationText: String
    /// `at $0.2118`, the price half of line two (flows.md v2.3).
    public let priceText: String
    public let state: RiskState
    /// A card in Caution or Danger, a quiet row at Safe.
    public let isCard: Bool

    /// `held` is the form the list keeps through the return band; the figures and words are always of now.
    public init(snapshot: PositionSnapshot, baseAsset: String, held: RiskState? = nil) {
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
        distanceText = NumberFormat.distance(
            snapshot.risk.distanceToLiquidation, liquidation: snapshot.liquidationPrice)
        liquidationText =
            NumberFormat.liquidationSentence(snapshot.liquidationPrice, direction: position.direction)
        priceText = NumberFormat.liquidationAt(snapshot.liquidationPrice, direction: position.direction)
        state = snapshot.assessment.state
        isCard = (held ?? state) != .safe
        stateWord = snapshot.assessment.label
        rowLabel = snapshot.assessment.rowLabel
    }

    /// The full label, `Caution · under 5% to liquidation` or `Danger`, nothing at Safe. VoiceOver reads this one.
    public let stateWord: String?
    /// The short label the row shows: `Caution · under 5%`, `Caution · over half lost` or `Danger`.
    public let rowLabel: String?

    /// Line two as one string: `4.3% to liquidation at $0.2118 · Caution · under 5%`.
    public var rowLine: String {
        "\(distanceText) to liquidation" + (priceText.isEmpty ? "" : " " + priceText)
            + (rowLabel.map { " \u{00B7} \($0)" } ?? "")
    }

    /// The list's summary line: `3 open · Unrealised −$78.39, before fees`.
    public static func summary(_ snapshots: [PositionSnapshot]) -> String {
        let pnl = snapshots.reduce(Decimal(0)) { $0 + $1.unrealisedPnL.cents }
        return "\(snapshots.count) open \u{00B7} Unrealised \(NumberFormat.signedDollars(pnl)), before fees"
    }
}
