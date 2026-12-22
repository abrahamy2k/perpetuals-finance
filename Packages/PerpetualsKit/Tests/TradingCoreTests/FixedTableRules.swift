import Foundation

@testable import TradingCore

/// The fixed table has one set of rules for every market. The product asks for each market's own; the tests of the
/// table say it once, here.
extension DemoAccount {
    @discardableResult
    mutating func process(
        marks: [String: Decimal], rules: TradingRules = DemoData.rules, fillIDs: [String] = []
    ) -> Events {
        process(marks: marks, rules: { _ in rules }, fillIDs: fillIDs)
    }

    @discardableResult
    mutating func close(positionID: String, share: Decimal, markPrice: Decimal) -> CloseEstimate? {
        close(positionID: positionID, share: share, markPrice: markPrice, rules: DemoData.rules)
    }

    @discardableResult
    mutating func resolvePending(_ id: String, outcome: PendingOutcome) -> PendingResolution? {
        resolvePending(id, outcome: outcome, rules: { _ in DemoData.rules })
    }
}
