import Foundation

/// A resting limit order that reached its price: it opened a position, or it was cancelled because available could not
/// pay its fee. Nothing else would tell the person, wherever they are.
public struct LimitEvent: Identifiable, Hashable, Sendable {
    /// The order.
    public let id: String
    /// The position it opened; `nil` when it was cancelled.
    public let positionID: String?
    /// `SOL limit long filled at $180.00.` or
    /// `SOL limit long cancelled. Not enough available for its $0.18 fee. $70.00 back to available.`
    public let text: String

    init(order: LimitOrder, positionID: String?, fee: Decimal) {
        id = order.id
        self.positionID = positionID
        let base = order.marketSymbol.replacingOccurrences(of: "-USD", with: "")
        let name = "\(base) limit \(order.direction.rawValue)"
        text =
            positionID == nil
            ? "\(name) cancelled. Not enough available for its \(NumberFormat.dollars(fee)) fee. "
                + "\(NumberFormat.dollars(order.margin)) back to available."
            : "\(name) filled at \(NumberFormat.price(order.limitPrice))."
    }
}
