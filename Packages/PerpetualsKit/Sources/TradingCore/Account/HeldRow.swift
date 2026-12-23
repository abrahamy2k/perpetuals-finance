import Foundation

/// The open positions as Positions lists them: which form each takes, and in what order. A position in Caution or
/// Danger is a card, a Safe one is a quiet row. The state here is held through the return band, so a price that wobbles
/// on a threshold does not make a position change form back and forth while someone looks at it.
public struct HeldRow: Identifiable, Hashable, Sendable {
    public let id: String
    public let state: RiskState
    let margin: Decimal
    let size: Decimal

    /// The list for these readings, riskiest first: state, then distance. `previous` is the list on screen.
    public static func rows(
        after previous: [HeldRow], _ snapshots: [PositionSnapshot], rule: RiskRule = .standard
    ) -> [HeldRow] {
        let before = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return
            snapshots
            .map { snapshot in
                let position = snapshot.position
                // Adding margin or closing a part is the person's own doing: the state is read fresh.
                let last = before[position.id].flatMap {
                    $0.margin == position.margin && $0.size == position.size ? $0.state : nil
                }
                let row = HeldRow(
                    id: position.id, state: rule.nextState(previous: last, reading: snapshot.risk),
                    margin: position.margin, size: position.size)
                return (row: row, distance: snapshot.risk.distanceToLiquidation)
            }
            .sorted {
                if $0.row.state != $1.row.state { return $0.row.state > $1.row.state }
                return $0.distance == $1.distance ? $0.row.id < $1.row.id : $0.distance < $1.distance
            }
            .map(\.row)
    }
}
