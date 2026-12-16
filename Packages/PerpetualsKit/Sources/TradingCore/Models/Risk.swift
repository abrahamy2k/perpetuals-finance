import Foundation

/// Risk state of a position, from best to worst.
public enum RiskState: Int, CaseIterable, Comparable, Codable, Sendable {
    case safe
    case caution
    case danger

    public static func < (lhs: RiskState, rhs: RiskState) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// Which reading set a non Safe state, for its reason line.
public enum RiskReason: String, CaseIterable, Codable, Sendable {
    /// "Under 5% from liquidation."
    case distanceUnder5
    /// "Under 2% from liquidation."
    case distanceUnder2
    /// "It has lost more than half of what it can lose before liquidation."
    case bufferUnder50
    /// "It has lost more than 80% of what it can lose before liquidation."
    case bufferUnder20
}

/// The two readings of how close a position is to liquidation.
public struct RiskReading: Hashable, Sendable {
    /// Gap between the mark price and the liquidation price, as a fraction of the mark price.
    public let distanceToLiquidation: Decimal
    /// Share of the loss allowance not yet used, as a fraction. 1 while in profit.
    public let bufferLeft: Decimal

    public init(distanceToLiquidation: Decimal, bufferLeft: Decimal) {
        self.distanceToLiquidation = distanceToLiquidation
        self.bufferLeft = bufferLeft
    }
}

/// The state read fresh, with the reading that set it.
public struct RiskAssessment: Hashable, Sendable {
    public let state: RiskState
    /// `nil` when Safe. A tie between the readings goes to the distance floor.
    public let reason: RiskReason?
    public let byBuffer: RiskState
    public let byDistance: RiskState

    public init(state: RiskState, reason: RiskReason?, byBuffer: RiskState, byDistance: RiskState) {
        self.state = state
        self.reason = reason
        self.byBuffer = byBuffer
        self.byDistance = byDistance
    }
}

/// A change of state worth announcing.
public struct RiskTransition: Hashable, Sendable {
    public enum Kind: String, Sendable {
        /// Fires its haptic, announcement and alert once.
        case worse
        /// Fires its recovery phrase.
        case better
    }

    public let from: RiskState
    public let to: RiskState
    public let kind: Kind

    /// The change between two states, or `nil` when there is none to announce.
    public static func between(_ previous: RiskState?, _ next: RiskState) -> RiskTransition? {
        guard let previous, previous != next else { return nil }
        return RiskTransition(from: previous, to: next, kind: next > previous ? .worse : .better)
    }
}

/// The risk rule: one rule, used on every screen.
///
/// The state is the worse of two readings, on unrounded values. The buffer reading:
/// above 50% Safe, 20 to 50% Caution, below 20% Danger. The distance floor: under 5%
/// at least Caution, under 2% Danger. A position is never Safe while less than 5% of
/// price separates the mark from liquidation. The thresholds are not validated with
/// people yet, so they are injected.
public struct RiskRule: Hashable, Codable, Sendable {
    /// Buffer above this is Safe.
    public let bufferSafeAbove: Decimal
    /// Buffer below this is Danger.
    public let bufferDangerBelow: Decimal
    /// Distance below this is at least Caution.
    public let distanceCautionBelow: Decimal
    /// Distance below this is Danger.
    public let distanceDangerBelow: Decimal
    /// Extra buffer a price driven return to a better state needs.
    public let bufferBand: Decimal
    /// Extra distance a price driven return to a better state needs.
    public let distanceBand: Decimal

    public init(
        bufferSafeAbove: Decimal,
        bufferDangerBelow: Decimal,
        distanceCautionBelow: Decimal,
        distanceDangerBelow: Decimal,
        bufferBand: Decimal,
        distanceBand: Decimal
    ) {
        self.bufferSafeAbove = bufferSafeAbove
        self.bufferDangerBelow = bufferDangerBelow
        self.distanceCautionBelow = distanceCautionBelow
        self.distanceDangerBelow = distanceDangerBelow
        self.bufferBand = bufferBand
        self.distanceBand = distanceBand
    }

    /// Buffer 50% and 20%, distance floor 5% and 2%, bands of 5 and 0.5 points.
    public static let standard = RiskRule(
        bufferSafeAbove: .exact("0.50"),
        bufferDangerBelow: .exact("0.20"),
        distanceCautionBelow: .exact("0.05"),
        distanceDangerBelow: .exact("0.02"),
        bufferBand: .exact("0.05"),
        distanceBand: .exact("0.005")
    )

    public func state(byBuffer buffer: Decimal) -> RiskState {
        if buffer > bufferSafeAbove { return .safe }
        return buffer >= bufferDangerBelow ? .caution : .danger
    }

    public func state(byDistance distance: Decimal) -> RiskState {
        if distance < distanceDangerBelow { return .danger }
        return distance < distanceCautionBelow ? .caution : .safe
    }

    /// The state read fresh, with no memory of the previous one.
    public func assess(_ reading: RiskReading) -> RiskAssessment {
        let byBuffer = state(byBuffer: reading.bufferLeft)
        let byDistance = state(byDistance: reading.distanceToLiquidation)
        let worse = max(byBuffer, byDistance)
        let reason: RiskReason?
        switch worse {
        case .safe: reason = nil
        case .caution: reason = byDistance == worse ? .distanceUnder5 : .bufferUnder50
        case .danger: reason = byDistance == worse ? .distanceUnder2 : .bufferUnder20
        }
        return RiskAssessment(state: worse, reason: reason, byBuffer: byBuffer, byDistance: byDistance)
    }

    /// The state after a price driven update.
    ///
    /// A worse state is entered the moment a threshold is crossed; a better one only when
    /// it holds with the band: Caution from Danger needs buffer ≥ 25% and distance ≥ 2.5%,
    /// Safe needs buffer > 55% and distance ≥ 5.5%. With no previous state, or after a user
    /// action (adding margin, closing part), pass `nil` to read fresh.
    public func nextState(previous: RiskState?, reading: RiskReading) -> RiskState {
        let fresh = assess(reading).state
        guard let previous, fresh < previous else { return fresh }

        let buffer = reading.bufferLeft
        let distance = reading.distanceToLiquidation
        let clearsSafe =
            buffer > bufferSafeAbove + bufferBand && distance >= distanceCautionBelow + distanceBand
        if previous == .caution { return clearsSafe ? .safe : .caution }

        let clearsCaution =
            buffer >= bufferDangerBelow + bufferBand && distance >= distanceDangerBelow + distanceBand
        guard clearsCaution else { return .danger }
        return clearsSafe ? .safe : .caution
    }
}

/// Where the marker sits on the Distance meter.
public struct MeterPosition: Hashable, Sendable {
    /// Meter domain: 0 to 20% of mark price, linear, measured from the line.
    public static let domain = Decimal.exact("0.20")

    /// Position on the track from the line, 0 to 1.
    public let fraction: Decimal
    /// True from the end of the domain: the marker pins to the far end and the figure carries the true value.
    public let isPinned: Bool

    /// The marker for a gap to the line, as a fraction of the mark price.
    public init(gap: Decimal) {
        isPinned = gap >= Self.domain
        fraction = isPinned ? 1 : max(0, gap) / Self.domain
    }
}

extension Sequence where Element == PositionSnapshot {
    /// Positions ordered so the one that needs attention first comes first:
    /// state (Danger, Caution, Safe), then distance, then identifier for a stable order.
    public func sortedByRisk(rule: RiskRule = .standard) -> [PositionSnapshot] {
        sorted { lhs, rhs in
            let left = rule.assess(lhs.risk).state
            let right = rule.assess(rhs.risk).state
            if left != right { return left > right }
            if lhs.risk.distanceToLiquidation != rhs.risk.distanceToLiquidation {
                return lhs.risk.distanceToLiquidation < rhs.risk.distanceToLiquidation
            }
            return lhs.position.id < rhs.position.id
        }
    }
}
