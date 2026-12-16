import Foundation
import XCTest

@testable import TradingCore

final class RiskRuleTests: XCTestCase {
    private let rule = RiskRule.standard

    private func reading(distance: String = "1", buffer: String = "1") -> RiskReading {
        RiskReading(distanceToLiquidation: .exact(distance), bufferLeft: .exact(buffer))
    }

    func testBufferBoundaries() {
        XCTAssertEqual(rule.assess(reading(buffer: "0.501")).state, .safe)
        XCTAssertEqual(rule.assess(reading(buffer: "0.50")).state, .caution)
        XCTAssertEqual(rule.assess(reading(buffer: "0.20")).state, .caution)
        XCTAssertEqual(rule.assess(reading(buffer: "0.199")).state, .danger)
    }

    func testDistanceFloor() {
        XCTAssertEqual(rule.assess(reading(distance: "0.05")).state, .safe)
        XCTAssertEqual(rule.assess(reading(distance: "0.0499")).state, .caution)
        XCTAssertEqual(rule.assess(reading(distance: "0.02")).state, .caution)
        XCTAssertEqual(rule.assess(reading(distance: "0.0199")).state, .danger)
    }

    /// The state is the worse reading; a tie goes to the distance floor for the reason line.
    func testWorseReadingAndReason() {
        let fresh80x = rule.assess(reading(distance: "0.0075", buffer: "1"))
        XCTAssertEqual(fresh80x.state, .danger)
        XCTAssertEqual(fresh80x.reason, .distanceUnder2)

        let doge = rule.assess(reading(distance: "0.0434", buffer: "0.433"))
        XCTAssertEqual(doge.state, .caution)
        XCTAssertEqual(doge.reason, .distanceUnder5)

        let deepLoss = rule.assess(reading(distance: "0.10", buffer: "0.15"))
        XCTAssertEqual(deepLoss.state, .danger)
        XCTAssertEqual(deepLoss.reason, .bufferUnder20)
        XCTAssertNil(rule.assess(reading()).reason)
    }

    /// A worse state is entered at once; a better one only through the band.
    func testHysteresis() {
        XCTAssertEqual(rule.nextState(previous: .safe, reading: reading(distance: "0.049")), .caution)
        XCTAssertEqual(rule.nextState(previous: .caution, reading: reading(distance: "0.051")), .caution)
        XCTAssertEqual(rule.nextState(previous: .caution, reading: reading(distance: "0.055", buffer: "0.56")), .safe)
        XCTAssertEqual(rule.nextState(previous: .danger, reading: reading(distance: "0.024", buffer: "0.3")), .danger)
        XCTAssertEqual(rule.nextState(previous: .danger, reading: reading(distance: "0.025", buffer: "0.25")), .caution)
        XCTAssertEqual(rule.nextState(previous: nil, reading: reading(distance: "0.051")), .safe)
        XCTAssertEqual(RiskTransition.between(.safe, .danger)?.kind, .worse)
        XCTAssertEqual(RiskTransition.between(.danger, .caution)?.kind, .better)
        XCTAssertNil(RiskTransition.between(nil, .danger))
    }

    func testMeterDomainAndFreshTickets() {
        XCTAssertEqual(MeterPosition(gap: .exact("0.195")).fraction, .exact("0.975"))
        XCTAssertTrue(MeterPosition(gap: .exact("0.2")).isPinned)
        XCTAssertEqual(MeterPosition(gap: .exact("0.25")).fraction, 1)
        let rules = TradingRules.demo
        XCTAssertEqual(OrderTicket.rememberedLeverage(last: 18, rules: rules), 18)
        XCTAssertEqual(OrderTicket.rememberedLeverage(last: 19, rules: rules), 3)
        XCTAssertEqual(OrderTicket.rememberedLeverage(last: nil, rules: rules), 3)
    }

    func testStatesAreOrderedBySeverity() {
        XCTAssertLessThan(RiskState.safe, .caution)
        XCTAssertLessThan(RiskState.caution, .danger)
    }
}
