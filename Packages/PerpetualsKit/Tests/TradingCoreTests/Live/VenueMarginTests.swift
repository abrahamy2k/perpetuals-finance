import Foundation
import XCTest

@testable import TradingCore

/// The venue's isolated liquidation with its maintenance rule and margin tiers (flows.md §7 Live mode).
final class VenueMarginTests: XCTestCase {
    private let sol = VenueMarginRule(maxLeverage: 25)

    func testMaintenanceRateIsHalfTheInitialMarginAtMaximumLeverage() {
        XCTAssertEqual(MarginTier(lowerBound: 0, maxLeverage: 25).maintenanceRate, .exact("0.02"))
        XCTAssertEqual(MarginTier(lowerBound: 0, maxLeverage: 40).maintenanceRate, .exact("0.0125"))
        XCTAssertEqual(sol.tiers, [MarginTier(lowerBound: 0, maxLeverage: 25)])
    }

    /// live-data.md §6: a SOL long of $70 at 5X from $187.01 with maxLeverage 25 reads $152.67.
    func testLiquidationChargesMaintenanceAtTheLiquidationPrice() {
        let rules = TradingRules.live(margin: sol)
        let long = rules.liquidationPrice(direction: .long, entryPrice: .exact("187.01"), margin: 70, size: 350)
        let short = rules.liquidationPrice(direction: .short, entryPrice: .exact("187.01"), margin: 70, size: 350)
        XCTAssertEqual(long.rounded(scale: 10), .exact("152.6612244898"))
        XCTAssertEqual(short.rounded(scale: 10), .exact("220.0117647059"))
        XCTAssertEqual(NumberFormat.liquidationPrice(long, direction: .long), "$152.67")
        XCTAssertEqual(NumberFormat.liquidationPrice(short, direction: .short), "$220.01")
        let largestLoss = rules.largestLoss(direction: .long, entryPrice: .exact("187.01"), margin: 70, size: 350)
        XCTAssertEqual(largestLoss.rounded(scale: 8), .exact("64.28571429"))
    }

    /// A position worth more than the tier bound at its liquidation price uses the next tier and its deduction.
    func testLiquidationInTheSecondTierKeepsEquityEqualToMaintenance() {
        let btc = VenueMarginRule(
            maxLeverage: 40,
            tiers: [MarginTier(lowerBound: 150_000_000, maxLeverage: 20), MarginTier(lowerBound: 0, maxLeverage: 40)]
        )
        XCTAssertEqual(btc.deductions, [0, 1_875_000])
        let entry = Decimal.exact("118142.72")
        let liquidation = btc.liquidation(direction: .long, entryPrice: entry, margin: 10_000_000, size: 200_000_000)
        XCTAssertEqual(liquidation.tierIndex, 1)
        XCTAssertEqual(liquidation.price.rounded(scale: 8), .exact("113977.43179487"))
        let quantity = Decimal(200_000_000) / entry
        let equity = 10_000_000 + quantity * (liquidation.price - entry)
        let maintenance = liquidation.maintenanceRate * quantity * liquidation.price - liquidation.deduction
        XCTAssertEqual(equity.rounded(scale: 6), maintenance.rounded(scale: 6))
    }

    func testSmallPositionsStayInTheBaseTier() {
        let btc = VenueMarginRule(
            maxLeverage: 40,
            tiers: [MarginTier(lowerBound: 0, maxLeverage: 40), MarginTier(lowerBound: 150_000_000, maxLeverage: 20)]
        )
        let liquidation = btc.liquidation(direction: .short, entryPrice: .exact("118142.72"), margin: 50, size: 500)
        XCTAssertEqual(liquidation.tierIndex, 0)
        XCTAssertEqual(liquidation.deduction, 0)
    }

    func testALongAtOneTimesHasNoLiquidationAboveZero() {
        let rules = TradingRules.live(margin: VenueMarginRule(maxLeverage: 10))
        XCTAssertEqual(rules.liquidationPrice(direction: .long, entryPrice: 100, margin: 100, size: 100), 0)
    }

    func testLiveRulesUseTheVenueFeeAndKeepTheMinimumMargin() {
        let rules = TradingRules.live(margin: sol)
        XCTAssertEqual(rules.feeRate, .exact("0.00045"))
        XCTAssertEqual(rules.minimumMargin, 10)
        XCTAssertEqual(rules.maintenanceMarginRate, .exact("0.02"))
        XCTAssertEqual(TradingMath.fee(notional: 350, rate: rules.feeRate), .exact("0.1575"))
        XCTAssertEqual(TradingMath.fee(notional: 350, rate: TradingRules.demo.feeRate), .exact("0.175"))
    }

    func testPositionSnapshotFollowsTheLiveRule() throws {
        let position = Position(
            id: "live-sol", marketSymbol: "SOL-USD", direction: .long, leverage: 5, margin: 70, size: 350,
            entryPrice: .exact("187.01")
        )
        let snapshot = position.snapshot(markPrice: .exact("187.01"), rules: .live(margin: sol))
        XCTAssertEqual(NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: .long), "$152.67")
        XCTAssertEqual(snapshot.largestLoss.rounded(scale: 8), .exact("64.28571429"))
        let demo = position.snapshot(markPrice: .exact("187.01"), rules: .demo)
        XCTAssertEqual(NumberFormat.liquidationPrice(demo.liquidationPrice, direction: .long), "$150.55")
    }

    /// A remembered leverage above the venue maximum is clamped first, then kept only if it opens Safe.
    func testRememberedLeverageIsClampedToTheVenueMaximum() {
        let five = TradingRules.live(margin: VenueMarginRule(maxLeverage: 5))
        XCTAssertEqual(OrderTicket.rememberedLeverage(last: 10, rules: five, maximum: 5), 5)
        let twenty = TradingRules.live(margin: VenueMarginRule(maxLeverage: 20))
        XCTAssertEqual(twenty.moveToLiquidation(leverage: 20).rounded(scale: 8), .exact("0.02439024"))
        XCTAssertEqual(OrderTicket.rememberedLeverage(last: 40, rules: twenty, maximum: 20), 3)
        let two = TradingRules.live(margin: VenueMarginRule(maxLeverage: 2))
        XCTAssertEqual(OrderTicket.rememberedLeverage(last: nil, rules: two, maximum: 2), 2)
        XCTAssertEqual(OrderTicket.rememberedLeverage(last: 18, rules: .demo), 18)
    }
}
