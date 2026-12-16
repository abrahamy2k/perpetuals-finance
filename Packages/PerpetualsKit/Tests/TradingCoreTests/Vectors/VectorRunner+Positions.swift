import Foundation

@testable import TradingCore

extension VectorRunner {
    func runPositions() {
        for item in vectors["positions"].array {
            let id = item["id"].text
            visit(id)
            guard let position = definedPosition(item["positionId"].text) else {
                expect(item["positionId"].text, "a defined position", id)
                continue
            }
            let snapshot = position.snapshot(markPrice: decimal(item["markPrice"]), rules: rules)
            checkPosition(snapshot, item["expected"], id)
        }
    }

    private func checkPosition(_ snapshot: PositionSnapshot, _ expected: JSON, _ id: String) {
        let direction = snapshot.position.direction
        let asset = String(snapshot.position.marketSymbol.split(separator: "-").first ?? "")
        let risk = snapshot.risk
        let figures = [
            Figure(
                key: "quantity", value: snapshot.quantity, shown: NumberFormat.quantity(snapshot.quantity, asset: asset)
            ),
            Figure(
                key: "liquidationPrice",
                value: snapshot.liquidationPrice,
                shown: NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: direction)
            ),
            Figure(
                key: "unrealisedPnL",
                value: snapshot.unrealisedPnL,
                shown: NumberFormat.signedDollars(snapshot.unrealisedPnL)
            ),
            Figure(
                key: "returnOnMargin",
                value: snapshot.returnOnMargin,
                shown: NumberFormat.signedPercent(snapshot.returnOnMargin)
            ),
            Figure(
                key: "distanceToLiquidation",
                value: risk.distanceToLiquidation,
                shown: NumberFormat.riskPercent(risk.distanceToLiquidation)
            ),
            Figure(key: "bufferLeft", value: risk.bufferLeft, shown: NumberFormat.bufferPercent(risk.bufferLeft)),
            Figure(
                key: "effectiveLeverage",
                value: snapshot.effectiveLeverage,
                shown: NumberFormat.effectiveLeverage(snapshot.effectiveLeverage)
            ),
            Figure(key: "largestLoss", value: snapshot.largestLoss, shown: NumberFormat.dollars(snapshot.largestLoss)),
        ]
        expectFigures(figures, expected, id)
        expect(direction == .long ? "below" : "above", expected["distanceToLiquidation"]["side"].text, id)
        expect(snapshot.isLiquidated, expected["isLiquidated"].bool ?? false, id)
        expect(assessment(snapshot.assessment), expectedAssessment(expected), id)
        let meter = MeterPosition(gap: snapshot.risk.distanceToLiquidation)
        expectScaled(meter.fraction, expected["meter"]["marker"], "\(id) marker")
        expect(meter.isPinned, expected["meter"]["pinned"].bool ?? false, id)
        expect(NumberFormat.meterMarker(meter.fraction), expected["meter"]["display"].text, id)
        expectScaled(MeterPosition(gap: snapshot.entryGap).fraction, expected["meter"]["entryTick"], "\(id) entry tick")
    }

    func runAccount() {
        let account = vectors["account"]
        let id = account["id"].text
        visit(id)
        let snapshots: [PositionSnapshot] = account["positionIds"].array.compactMap { raw in
            let mark = vectors["positions"].array.first { $0["positionId"].string == raw.string }?["markPrice"]
            guard let mark, let position = definedPosition(raw.text) else { return nil }
            return position.snapshot(markPrice: decimal(mark), rules: rules)
        }
        let summary = AccountSummary(available: decimal(account["available"]), snapshots: snapshots)
        let expected = account["expected"]
        expect(NumberFormat.dollars(summary.marginInPositions), expected["marginInPositions"]["display"].text, id)
        expect(NumberFormat.signedDollars(summary.unrealisedPnL), expected["unrealisedPnL"]["display"].text, id)
        expect(NumberFormat.dollars(summary.equity), expected["equity"]["display"].text, id)
        expect(summary.equity, decimal(expected["equity"]["value"]), id)
    }
}
