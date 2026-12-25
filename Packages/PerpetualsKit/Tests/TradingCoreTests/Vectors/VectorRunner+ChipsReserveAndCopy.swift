import Foundation

@testable import TradingCore

extension VectorRunner {
    /// Add margin chips: Leave Danger and Clear warning amounts.
    func runAddMarginChips() {
        for item in vectors["addMarginChips"].array {
            let id = item["id"].text
            visit(id)
            guard let position = definedPosition(item["positionId"].text) else {
                expect(item["positionId"].text, "a defined position", id)
                continue
            }
            let mark = decimal(item["markPrice"])
            let chips = AddMarginChips.chips(position, markPrice: mark, rules: rules)
            let expected = item["expected"]
            expect(
                name(position.snapshot(markPrice: mark, rules: rules).assessment.state), expected["state"].text,
                "\(id) state")
            for (key, title) in [("leaveDanger", "Leave Danger"), ("reachSafe", "Clear warning")] {
                let chip = chips.first { $0.title == title }
                if expected[key].isNull {
                    expect(chip == nil, true, "\(id) \(key) absent")
                } else {
                    expectScaled(chip?.amount, expected[key]["amount"], "\(id) \(key)")
                    expect(
                        chip.map { "\($0.title) \(NumberFormat.wholeOrCents($0.amount))" },
                        expected[key]["label"].string, "\(id) \(key) label")
                }
            }
        }
    }

    /// A resting limit's margin moves from available to reserved; equity is unchanged.
    func runReserve() {
        for item in vectors["reserve"].array {
            let id = item["id"].text
            visit(id)
            let ids = item["positionIds"].array.map(\.text)
            let positions = DemoData.positions.filter { ids.contains($0.id) }
            var account = DemoAccount(available: decimal(item["startAvailable"]), positions: positions, history: [])
            let sol = market("SOL-USD", price: "180")
            for margin in item["orderMargins"].array {
                let ticket = OrderTicket(market: sol, direction: .long, kind: .limit(price: 180), leverage: 5)
                account.place(OrderPreview(ticket: ticket, amount: decimal(margin), rules: rules))
            }
            let snapshots = positions.compactMap { position in
                DemoData.market(position.marketSymbol).map { position.snapshot(markPrice: $0.price, rules: rules) }
            }
            let expected = item["expected"]
            let figures = [
                Figure(key: "available", value: account.available, shown: NumberFormat.dollars(account.available)),
                Figure(
                    key: "reservedForOrders", value: account.reserved, shown: NumberFormat.dollars(account.reserved)),
                Figure(
                    key: "equity", value: account.equity(snapshots),
                    shown: NumberFormat.dollars(account.equity(snapshots))
                ),
            ]
            expectFigures(figures, expected, id)
        }
    }

    /// Banner lines and state labels with their thresholds.
    func runCopy() {
        for item in vectors["copy"]["banners"].array {
            let id = item["id"].text
            visit(id)
            let banner: ConfirmationBanner? =
                switch item["kind"].text {
                case "closedPart": .closedPart(share: decimal(item["share"]), returned: decimal(item["returned"]))
                case "fundsAdded": .fundsAdded(amount: decimal(item["amount"]))
                case "orderCancelled": .orderCancelled(amount: decimal(item["amount"]))
                case "autoCloseSet": .autoCloseSet
                case "autoCloseRemoved": .autoCloseRemoved
                default: nil
                }
            expect(banner?.text, item["expected"].string, id)
        }
        runStateLabels()
    }

    /// State labels: the full label, the row's short label and the row's line two (flows.md v2.3).
    func runStateLabels() {
        for item in vectors["copy"]["stateLabel"].array {
            let id = item["id"].text
            visit(id)
            guard let position = definedPosition(item["positionId"].text) else {
                expect(item["positionId"].text, "a defined position", id)
                continue
            }
            let assessment = position.snapshot(markPrice: decimal(item["markPrice"]), rules: rules).assessment
            expect(name(assessment.state), item["expected"]["state"].text, "\(id) state")
            expect(assessment.reason?.rawValue, item["expected"]["reason"].string, "\(id) reason")
            expect(assessment.label, item["expected"]["label"].string, "\(id) label")
            if item["expected"].has("rowLabel") {
                expect(assessment.rowLabel, item["expected"]["rowLabel"].string, "\(id) rowLabel")
            }
            if item["expected"].has("rowLine") {
                let snapshot = position.snapshot(markPrice: decimal(item["markPrice"]), rules: rules)
                let row = PositionRow(snapshot: snapshot, baseAsset: String(position.marketSymbol.prefix { $0 != "-" }))
                expect(row.rowLine, item["expected"]["rowLine"].string, "\(id) rowLine")
            }
        }
    }
}
