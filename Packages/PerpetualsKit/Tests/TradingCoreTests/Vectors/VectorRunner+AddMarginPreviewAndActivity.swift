import Foundation

@testable import TradingCore

/// Chip order, the Add margin preview, activity order and ownership, return on the margin
/// now for Auto close, and the count aware and margin added copy.
extension VectorRunner {
    func runAddMarginPreviewAndActivity() {
        runChipOrder()
        runAddMarginPreview()
        runActivity()
        runAutoCloseMarginNow()
        runNoticeAndMarginAddedCopy()
    }

    /// Chips shown Reach Safe first, none selected on open.
    private func runChipOrder() {
        for item in vectors["addMarginChips"].array where item["expected"].has("order") {
            let id = item["id"].text
            guard let position = definedPosition(item["positionId"].text) else { continue }
            let chips = AddMarginChips.chips(position, markPrice: decimal(item["markPrice"]), rules: rules)
            expect(
                chips.map { "\($0.title) \(NumberFormat.wholeOrCents($0.amount))" },
                item["expected"]["order"].array.map(\.text), "\(id) order")
            expect(item["expected"]["selectedOnOpen"].isNull, true, "\(id) selectedOnOpen")
        }
    }

    private func runAddMarginPreview() {
        for item in vectors["addMarginPreview"].array {
            let id = item["id"].text
            visit(id)
            guard let position = definedPosition(item["positionId"].text) else {
                expect(item["positionId"].text, "a defined position", id)
                continue
            }
            let state = AddMarginState.evaluate(
                position, amount: decimal(item["amount"]), available: 1_000_000, markPrice: decimal(item["markPrice"]),
                rules: rules)
            guard case .valid(let result) = state else {
                expect("invalid", "valid", id)
                continue
            }
            let copy = AddMarginPreviewCopy(result, reachSafeChosen: item["chip"].text == "reachSafe")
            let expected = item["expected"]
            expect(
                NumberFormat.liquidationPrice(result.after.liquidationPrice, direction: position.direction),
                expected["liquidationPrice"].text, "\(id) liquidationPrice")
            expect(
                NumberFormat.riskPercent(result.after.risk.distanceToLiquidation),
                expected["distanceToLiquidation"].text, "\(id) distance")
            expect(NumberFormat.riskPercent(result.after.risk.bufferLeft), expected["bufferLeft"].text, "\(id) buffer")
            expect(name(result.after.assessment.state), expected["stateAfter"].text, "\(id) stateAfter")
            expect(
                [copy.distanceLine, copy.stateLine], expected["cardLines"].array.map(\.string), "\(id) cardLines")
            expect(copy.leverageRow, expected["leverageRow"].text, "\(id) leverageRow")
            expect(copy.stateRow, expected["stateRow"].text, "\(id) stateRow")
            expect(copy.safeRule, expected["safeRule"].string, "\(id) safeRule")
        }
    }

    /// Ledgers built from offsets: newest first, relative times, and a position's own events.
    private func runActivity() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func entries(_ item: JSON) -> [ActivityEntry] {
            item["entries"].array.map { entry in
                ActivityEntry(
                    id: entry["id"].text, kind: .funding, marketSymbol: nil, amount: 0,
                    at: now.addingTimeInterval(-Double(entry["offsetHours"].int ?? 0) * 3_600),
                    positionID: entry["positionId"].string)
            }
        }
        for item in vectors["activity"]["order"].array {
            let id = item["id"].text
            visit(id)
            let sorted = DemoAccount.newestFirst(entries(item))
            expect(sorted.map(\.id), item["expected"]["ids"].array.map(\.text), "\(id) ids")
            if item["expected"].has("times") {
                expect(
                    sorted.compactMap(\.at).map { RelativeTime.text($0, now: now) },
                    item["expected"]["times"].array.map(\.text), "\(id) times")
            }
        }
        for item in vectors["activity"]["byPosition"].array {
            let id = item["id"].text
            visit(id)
            let owned = DemoAccount.newestFirst(entries(item)).filter { $0.positionID == item["positionId"].text }
            expect(owned.map(\.id), item["expected"]["ids"].array.map(\.text), "\(id) ids")
        }
        for item in vectors["activity"]["seeded"].array {
            let id = item["id"].text
            visit(id)
            let account = DemoAccount(now: now)
            let opened = account.openedAt[item["positionId"].text]
            let time = opened.map { RelativeTime.text($0, now: now) }
            expect(time, item["expected"]["time"].string, "\(id) time")
            let entry = account.positions.first { $0.id == item["positionId"].text }?.entryPrice
            expect(
                entry.map { "Entry \(NumberFormat.price($0)) \u{00B7} \(time ?? "")" },
                item["expected"]["rowLine"].string, "\(id) rowLine")
        }
    }

    private func runAutoCloseMarginNow() {
        for item in vectors["autoCloseMarginNow"].array {
            let id = item["id"].text
            visit(id)
            guard let position = definedPosition(item["positionId"].text) else {
                expect(item["positionId"].text, "a defined position", id)
                continue
            }
            let margin = position.margin + decimal(item["marginAdded"])
            expectScaled(margin, item["marginNow"], "\(id) marginNow")
            let basis = AutoCloseBasis(
                direction: position.direction, referencePrice: position.entryPrice, leverage: position.leverage,
                liquidationPrice: 0, size: position.size, entryPrice: position.entryPrice, margin: margin)
            let expected = item["expected"]
            let price: Decimal
            if item.has("target") {
                let exact = AutoCloseForm.exactPrice(forReturn: decimal(item["target"]), basis)
                expectScaled(exact, expected["price"]["value"], "\(id) price")
                expect(
                    NumberFormat.price(AutoCloseForm.price(forReturn: decimal(item["target"]), basis)),
                    expected["price"]["display"].text, "\(id) price display")
                price = exact
            } else {
                price = decimal(item["price"])
                let ret = AutoCloseForm.returnOnMargin(atPrice: price, basis)
                expectScaled(ret, expected["returnOnMargin"]["value"], "\(id) return")
                expect(NumberFormat.signedPercent(ret), expected["returnOnMargin"]["display"].text, "\(id) return text")
            }
            let pnl = AutoCloseForm.resultValue(at: price, basis)
            expectScaled(pnl, expected["result"]["value"], "\(id) result")
            expect(
                pnl.map { NumberFormat.signedDollars($0) }, expected["result"]["display"].string, "\(id) result display"
            )
        }
    }

    private func runNoticeAndMarginAddedCopy() {
        for item in vectors["copy"]["secondPosition"].array {
            let id = item["id"].text
            visit(id)
            let direction: Direction = item["direction"].text == "short" ? .short : .long
            expect(
                TicketCopy.secondPosition(
                    base: item["asset"].text, direction: direction, count: item["openCount"].int ?? 1),
                item["expected"].string, id)
        }
        for item in vectors["copy"]["marginAdded"].array {
            let id = item["id"].text
            visit(id)
            guard let position = definedPosition(item["positionId"].text) else {
                expect(item["positionId"].text, "a defined position", id)
                continue
            }
            let amount = decimal(item["amount"])
            var topped = position
            topped.margin += amount
            let liquidation = topped.snapshot(markPrice: position.entryPrice, rules: rules).liquidationPrice
            expect(
                TicketCopy.marginAdded(
                    amount: amount, liquidation: liquidation, direction: position.direction, margin: topped.margin),
                item["expected"].string, id)
        }
    }
}
