import XCTest

@testable import TradingCore

/// The scale, gridlines and liquidation label of a position's chart, on the figures of the specification.
final class ChartScaleTests: XCTestCase {
    private func prices(_ values: [Decimal]) -> [String] { values.map { NumberFormat.price($0) } }

    func testDOGECautionDomainAndGridlines() {
        let scale = ChartScale(
            low: .exact("0.2214"), high: .exact("0.2340"), entry: .exact("0.2340"), liquidation: .exact("0.2118"),
            mark: .exact("0.2214"), direction: .long)
        XCTAssertTrue(scale.liquidationInside)
        XCTAssertEqual(NumberFormat.price(scale.domainLow), "$0.2100")
        XCTAssertEqual(NumberFormat.price(scale.domainHigh), "$0.2358")
        XCTAssertEqual(prices(scale.gridlines), ["$0.2150", "$0.2200", "$0.2250", "$0.2300", "$0.2350"])
        XCTAssertNil(scale.edgeLabel)
    }

    func testSOLDangerDomainAndGridlines() {
        let scale = ChartScale(
            low: .exact("150.80"), high: .exact("187.01"), entry: .exact("182.40"), liquidation: .exact("146.84"),
            mark: .exact("150.80"), direction: .long)
        XCTAssertEqual(NumberFormat.price(scale.domainLow), "$143.63")
        XCTAssertEqual(NumberFormat.price(scale.domainHigh), "$190.22")
        XCTAssertEqual(prices(scale.gridlines), ["$150.00", "$160.00", "$170.00", "$180.00", "$190.00"])
    }

    func testFarLiquidationBecomesAnEdgeLabel() {
        let sol = ChartScale(
            low: .exact("182.40"), high: .exact("187.01"), entry: .exact("182.40"), liquidation: .exact("146.84"),
            mark: .exact("187.01"), direction: .long)
        XCTAssertFalse(sol.liquidationInside)
        XCTAssertEqual(sol.edgeLabel, "Liquidation $146.84 \u{00B7} 21.4% below")
        // A quarter of the span is added under the data for the edge label's band.
        XCTAssertEqual(NumberFormat.price(sol.domainLow), "$180.69")
        let eth = ChartScale(
            low: .exact("3790.12"), high: .exact("3842.50"), entry: .exact("3842.50"),
            liquidation: .exact("4207.53"), mark: .exact("3790.12"), direction: .short)
        XCTAssertEqual(eth.edgeLabel, "Liquidation $4,207.53 \u{00B7} 11.0% above")
    }

    func testEntryNearPlottedLiquidationMovesItToTheEdgeLabel() {
        let scale = ChartScale(
            low: .exact("95.50"), high: .exact("101.00"), entry: .exact("96.00"), liquidation: .exact("95.00"),
            mark: .exact("100.00"), direction: .long)
        XCTAssertFalse(scale.liquidationInside)
        XCTAssertEqual(scale.edgeLabel, "Liquidation $95.00 \u{00B7} 5.0% below")
        XCTAssertEqual(NumberFormat.price(scale.domainLow), "$93.47")
    }

    /// The edge label and the card over the chart say one distance, also when it is exactly on a step.
    func testTheEdgeLabelReadsTheDistanceOfThePosition() {
        for market in DemoData.markets {
            for leverage in 2...5 {
                let position = Position(
                    id: "p", marketSymbol: market.symbol, direction: .long, leverage: leverage, margin: 70,
                    size: 70 * Decimal(leverage), entryPrice: market.price)
                let snapshot = position.snapshot(markPrice: market.price, rules: DemoData.rules)
                let scale = ChartScale(
                    low: market.price, high: market.price * .exact("1.01"), entry: position.entryPrice,
                    liquidation: snapshot.liquidationPrice, mark: market.price, direction: .long)
                XCTAssertEqual(
                    scale.edgeLabel?.hasSuffix(
                        "\u{00B7} \(NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation)) below"), true,
                    "\(market.symbol) \(leverage)X")
            }
        }
    }
}
