import Foundation

/// The open positions as Positions lists them: which form each takes, and in what order. A position in Caution or
/// Danger is a card, a Safe one is a quiet row. The state here is held through the return band, so a price that
/// wobbles on a threshold does not make a position change form back and forth while someone looks at it.
public struct HeldPositions: Hashable, Sendable {
    public struct Row: Identifiable, Hashable, Sendable {
        public let id: String
        public let state: RiskState
        let margin: Decimal
        let size: Decimal

        public var isCard: Bool { state != .safe }
        /// Which position and in which form. A change in the list of these is what the screen animates.
        public var form: String { id + (isCard ? ":card" : ":row") }
    }

    /// Riskiest first: state, then distance.
    public let rows: [Row]

    public init() { rows = [] }

    private init(rows: [Row]) { self.rows = rows }

    /// The list for these readings, after the one on screen.
    public func next(_ snapshots: [PositionSnapshot], rule: RiskRule = .standard) -> HeldPositions {
        let before = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let read = snapshots.map { snapshot -> (row: Row, distance: Decimal) in
            let position = snapshot.position
            let last = before[position.id]
            // Adding margin or closing a part is the person's own doing: the state is read fresh.
            let isPriceDriven = last?.margin == position.margin && last?.size == position.size
            let state = rule.nextState(previous: isPriceDriven ? last?.state : nil, reading: snapshot.risk)
            let row = Row(id: position.id, state: state, margin: position.margin, size: position.size)
            return (row, snapshot.risk.distanceToLiquidation)
        }
        let sorted = read.sorted { left, right in
            if left.row.state != right.row.state { return left.row.state > right.row.state }
            if left.distance != right.distance { return left.distance < right.distance }
            return left.row.id < right.row.id
        }
        return HeldPositions(rows: sorted.map(\.row))
    }
}
