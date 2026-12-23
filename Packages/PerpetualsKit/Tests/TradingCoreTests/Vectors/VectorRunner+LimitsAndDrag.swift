import Foundation

@testable import TradingCore

extension VectorRunner {
    /// A resting limit whose fee cannot be paid is cancelled, and what each order says when it ends.
    func runLimitFee() {
        for item in vectors["limitFee"].array {
            let id = item["id"].text
            visit(id)
            var account = DemoAccount(available: decimal(item["start"]["available"]), positions: [], history: [])
            for (index, step) in item["steps"].array.enumerated() {
                let label = "\(id) step \(index + 1) \(step["op"].text)"
                let before = account.history.count
                let events = applyReward(step, to: &account, label)
                let added = Array(account.history.prefix(account.history.count - before))
                let expected = step["expected"]
                expectRewardStep(account, added: added, expected, label)
                guard expected.has("banners") else { continue }
                expect(events?.filled ?? [], expected["filled"].array.map(\.text), "\(label) filled")
                expect(events?.cancelled ?? [], expected["cancelled"].array.map(\.text), "\(label) cancelled")
                expect(events?.limits.map(\.text) ?? [], expected["banners"].array.map(\.text), "\(label) banners")
            }
        }
    }

    /// Where a limit price starts, a long below the price and a short above it.
    func runLimitStart() {
        for item in vectors["ticket"]["limitStart"].array {
            let id = item["id"].text
            visit(id)
            for direction in [Direction.long, .short] {
                let start = OrderTicket.startingLimit(price: decimal(item["currentPrice"]), direction: direction)
                let expected = item["expected"][direction.rawValue]
                expectScaled(start, expected["value"], "\(id) \(direction.rawValue)")
                expect(NumberFormat.price(start), expected["display"].text, "\(id) \(direction.rawValue) shown")
            }
        }
    }

    /// Take profit and stop loss by hand: where each line may rest, where it waits, and where a drag stops.
    func runAutoCloseDrag() {
        for item in vectors["autoCloseDrag"]["ranges"].array { runDragRange(item) }
        for item in vectors["autoCloseDrag"]["drags"].array { runDrag(item) }
    }

    private func runDragRange(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        guard let basis = dragBasis(item) else { return expect("no position", item["positionId"].text, id) }
        let side = dragSide(item)
        let expected = item["expected"]
        expect(dragReturn(AutoCloseDrag.topStep(basis)), decimal(expected["topOfScale"]), "\(id) top")
        let range = AutoCloseDrag.range(side, basis)
        let steps = [
            ("lowest", range?.lowerBound), ("highest", range?.upperBound),
            ("waitsAt", range.map { AutoCloseDrag.restStep(side, in: $0) }),
        ]
        for (key, step) in steps { expectStep(step, expected[key], basis, "\(id) \(key)") }
        expect(range == nil ? AutoCloseDrag.noStep : nil, expected["reason"].string, "\(id) reason")
    }

    private func runDrag(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        guard let basis = dragBasis(item), let range = AutoCloseDrag.range(dragSide(item), basis) else {
            return expect("no range", item["positionId"].text, id)
        }
        let asked = NSDecimalNumber(decimal: decimal(item["askedReturn"])).doubleValue
        let stop = AutoCloseDrag.stop(dragSide(item), at: asked, basis, in: range)
        let expected = item["expected"]
        expectStep(stop.step, expected, basis, id)
        let against: String? =
            switch stop.against {
            case .liquidation: "liquidation"
            case .current: "current"
            case nil: nil
            }
        expect(against, expected["against"].string, "\(id) against")
        expect(stop.reason, expected["reason"].string, "\(id) reason")
    }

    private func expectStep(_ step: Int?, _ expected: JSON, _ basis: AutoCloseBasis, _ label: String) {
        guard let step, expected.has("return") else {
            return expect(step == nil, !expected.has("return"), "\(label) no step")
        }
        let price = AutoCloseDrag.price(atStep: step, basis)
        expect(dragReturn(step), decimal(expected["return"]), "\(label) return")
        expectScaled(price, expected["price"]["value"], "\(label) price")
        expect(NumberFormat.price(price), expected["price"]["display"].text, "\(label) price shown")
        expectScaled(AutoCloseForm.resultValue(at: price, basis), expected["result"]["value"], "\(label) result")
        expect(AutoCloseForm.signedResult(at: price, basis), expected["result"]["display"].text, "\(label) shown")
    }

    private func dragReturn(_ step: Int) -> Decimal { AutoCloseDrag.returnStep * Decimal(step) }

    private func dragSide(_ item: JSON) -> AutoCloseSide {
        item["side"].text == "takeProfit" ? .takeProfit : .stopLoss
    }

    private func dragBasis(_ item: JSON) -> AutoCloseBasis? {
        guard let position = DemoData.positions.first(where: { $0.id == item["positionId"].text }) else { return nil }
        let mark = decimal(item["markPrice"])
        return AutoCloseBasis(
            direction: position.direction, referencePrice: mark, leverage: position.leverage,
            liquidationPrice: position.snapshot(markPrice: mark, rules: rules).liquidationPrice, size: position.size,
            entryPrice: position.entryPrice, margin: position.margin)
    }
}
