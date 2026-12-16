import Foundation

@testable import TradingCore

extension VectorRunner {
    func runRisk() {
        let risk = vectors["risk"]
        runThresholds(risk["thresholds"])
        for item in risk["assessments"].array {
            let id = item["id"].text
            visit(id)
            let reading = RiskReading(
                distanceToLiquidation: decimal(item["distance"]), bufferLeft: decimal(item["buffer"])
            )
            expect(assessment(riskRule.assess(reading)), expectedAssessment(item["expected"]), id)
        }
        for item in risk["freshTicket"].array {
            runFreshTicket(item)
        }
        let fresh = risk["freshStates"]
        visit(fresh["id"].text)
        let states = fresh["expected"].array.indices.map { index in
            name(freshAssessment(leverage: index + 1).state)
        }
        expect(states, fresh["expected"].array.map(\.text), fresh["id"].text)
        for item in risk["bandSteps"].array {
            let id = item["id"].text
            visit(id)
            let reading = RiskReading(
                distanceToLiquidation: decimal(item["distance"]), bufferLeft: decimal(item["buffer"])
            )
            let next = riskRule.nextState(previous: state(item["previous"]), reading: reading)
            expect(name(next), item["expected"].text, id)
        }
        for sequence in risk["hysteresis"].array {
            runHysteresis(sequence)
        }
    }

    private func runThresholds(_ thresholds: JSON) {
        expect(riskRule.bufferSafeAbove, decimal(thresholds["buffer"]["safeAbove"]), "buffer safe above")
        expect(riskRule.bufferDangerBelow, decimal(thresholds["buffer"]["dangerBelow"]), "buffer danger below")
        expect(riskRule.distanceCautionBelow, decimal(thresholds["distance"]["cautionBelow"]), "distance caution")
        expect(riskRule.distanceDangerBelow, decimal(thresholds["distance"]["dangerBelow"]), "distance danger")
        expect(riskRule.bufferBand, decimal(thresholds["band"]["buffer"]), "buffer band")
        expect(riskRule.distanceBand, decimal(thresholds["band"]["distance"]), "distance band")
        expect(MeterPosition.domain, decimal(thresholds["meterDomain"]), "meter domain")
    }

    private func freshDistance(leverage: Int) -> Decimal {
        TradingMath.moveToLiquidation(leverage: leverage, maintenanceMarginRate: rules.maintenanceMarginRate)
    }

    private func freshAssessment(leverage: Int) -> RiskAssessment {
        riskRule.assess(RiskReading(distanceToLiquidation: freshDistance(leverage: leverage), bufferLeft: 1))
    }

    private func runFreshTicket(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let expected = item["expected"]
        let leverage = item["leverage"].int ?? 0
        let distance = freshDistance(leverage: leverage)
        let result = freshAssessment(leverage: leverage)
        let meter = MeterPosition(gap: distance)
        expectScaled(distance, expected["distance"]["value"], id)
        expect(NumberFormat.riskPercent(distance), expected["distance"]["display"].text, id)
        expect(name(result.state), expected["state"].text, id)
        expect(result.reason?.rawValue, expected["reason"].string, id)
        expectScaled(meter.fraction, expected["meter"]["marker"], "\(id) marker")
        expect(meter.isPinned, expected["meter"]["pinned"].bool ?? false, id)
        expect(NumberFormat.meterMarker(meter.fraction), expected["meter"]["display"].text, id)
        expect(result.state != .safe, expected["highLeverageNotice"].bool ?? false, id)
    }

    private func runHysteresis(_ sequence: JSON) {
        let id = sequence["id"].text
        visit(id)
        var previous: RiskState?
        for step in sequence["steps"].array {
            let label = "\(id) at \(step["mark"].text)"
            guard
                let position = definedPosition(
                    sequence["positionId"].text, margin: optionalDecimal(step["position"]["margin"])
                )
            else {
                expect(sequence["positionId"].text, "a defined position", label)
                return
            }
            let snapshot = position.snapshot(markPrice: decimal(step["mark"]), rules: rules)
            let recompute = step["recompute"].bool ?? false
            let next = riskRule.nextState(previous: recompute ? nil : previous, reading: snapshot.risk)
            let expected = step["expected"]
            expect(name(next), expected["state"].text, label)
            expect(name(snapshot.assessment.state), expected["fresh"].text, label)
            expect(transition(RiskTransition.between(previous, next)), transition(expected["transition"]), label)
            expect(NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation), expected["distance"].text, label)
            expect(NumberFormat.bufferPercent(snapshot.risk.bufferLeft), expected["buffer"].text, label)
            previous = next
        }
    }

    private func transition(_ value: RiskTransition?) -> [String] {
        guard let value else { return [] }
        return [name(value.from), name(value.to), value.kind.rawValue]
    }

    private func transition(_ json: JSON) -> [String] {
        json.isNull ? [] : [json["from"].text, json["to"].text, json["kind"].text]
    }
}
