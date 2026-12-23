import Foundation

@testable import TradingCore

/// Where each Auto close line may rest, where it waits, and where a finger leaves it.
extension VectorRunner {
    func runAutoCloseDrag() {
        for item in vectors["autoCloseDrag"]["ranges"].array {
            let id = item["id"].text
            visit(id)
            guard let (basis, side) = dragCase(item, id) else { continue }
            let drag = AutoCloseDrag(basis: basis)
            let expected = item["expected"]
            let range = drag.ranges[side]
            expectReturn(drag.top, expected["topOfScale"], "\(id) topOfScale")
            expectStep(range?.lowerBound, expected["lowest"], drag, "\(id) lowest")
            expectStep(range?.upperBound, expected["highest"], drag, "\(id) highest")
            expectStep(drag.rest(side), expected["waitsAt"], drag, "\(id) waitsAt")
            expect(range == nil ? AutoCloseDrag.noStopFits : nil, expected["reason"].string, "\(id) reason")
        }
        for item in vectors["autoCloseDrag"]["drags"].array {
            let id = item["id"].text
            visit(id)
            guard let (basis, side) = dragCase(item, id) else { continue }
            let drag = AutoCloseDrag(basis: basis)
            let stop = drag.stop(side, target: Double(item["askedReturn"].text) ?? 0)
            let expected = item["expected"]
            expectStep(stop?.step, expected, drag, id)
            let against: String? =
                switch stop?.against {
                case .liquidation?: "liquidation"
                case .current?: "current"
                case nil: nil
                }
            expect(against, expected["against"].string, "\(id) against")
            expect(stop?.reason, expected["reason"].string, "\(id) reason")
        }
    }

    private func dragCase(_ item: JSON, _ id: String) -> (AutoCloseBasis, AutoCloseSide)? {
        guard let position = DemoData.positions.first(where: { $0.id == item["positionId"].text }) else {
            expect("no position", item["positionId"].text, id)
            return nil
        }
        let now = position.snapshot(markPrice: decimal(item["markPrice"]), rules: rules)
        let basis = AutoCloseBasis(
            direction: position.direction, referencePrice: now.markPrice, leverage: position.leverage,
            liquidationPrice: now.liquidationPrice, size: position.size, entryPrice: position.entryPrice,
            margin: position.margin)
        return (basis, item["side"].text == "takeProfit" ? .takeProfit : .stopLoss)
    }

    private func expectReturn(_ step: Int, _ expected: JSON, _ label: String) {
        expectScaled(AutoCloseDrag.step * Decimal(step), expected, label)
    }

    private func expectStep(_ step: Int?, _ expected: JSON, _ drag: AutoCloseDrag, _ label: String) {
        guard let step, expected.has("return") else {
            expect(step == nil, !expected.has("return"), "\(label) rests")
            return
        }
        expectReturn(step, expected["return"], "\(label) return")
        let basis = drag.basis
        let price = drag.price(at: step)
        expectScaled(price, expected["price"]["value"], "\(label) price")
        expect(NumberFormat.price(price), expected["price"]["display"].text, "\(label) price")
        let result = TradingMath.unrealisedPnL(
            direction: basis.direction, size: basis.size ?? 0, entryPrice: basis.entryPrice ?? basis.referencePrice,
            markPrice: price)
        expectScaled(result, expected["result"]["value"], "\(label) result")
        expect(NumberFormat.signedDollars(result), expected["result"]["display"].text, "\(label) result")
    }
}
