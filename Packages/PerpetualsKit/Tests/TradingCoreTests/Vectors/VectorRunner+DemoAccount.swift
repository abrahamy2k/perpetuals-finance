import Foundation

@testable import TradingCore

extension VectorRunner {
    /// The scripted demo account visits: every balance settles in cents (shared with the web core).
    func runDemoAccount() {
        for item in vectors["demoAccount"].array {
            let id = item["id"].text
            visit(id)
            let ids = item["start"]["positionIds"].array.map(\.text)
            var account = DemoAccount(
                available: decimal(item["start"]["available"]),
                positions: DemoData.positions.filter { ids.contains($0.id) },
                history: []
            )
            for (index, step) in item["steps"].array.enumerated() {
                let label = "\(id) step \(index + 1) \(step["op"].text)"
                let expected = step["expected"]
                apply(step, to: &account, label)
                expectScaled(account.available, expected["available"], "\(label) available")
                expect(NumberFormat.dollars(account.available), expected["availableDisplay"].text, "\(label) display")
                expect(account.positions.count, expected["positions"].int ?? -1, "\(label) positions")
                expect(account.orders.count, expected["orders"].int ?? -1, "\(label) orders")
            }
        }
    }

    private func apply(_ step: JSON, to account: inout DemoAccount, _ label: String) {
        let expected = step["expected"]
        switch step["op"].text {
        case "open":
            let preview = accountPreview(step, kind: .market, price: step["entryPrice"].text)
            account.open(preview, id: step["positionId"].text)
            expectScaled(preview.fee.cents, expected["feeCharged"], "\(label) fee")
        case "placeLimit":
            let preview = accountPreview(
                step, kind: .limit(price: decimal(step["limitPrice"])), price: step["limitPrice"].text)
            account.place(preview, id: step["orderId"].text)
        case "cancelLimit":
            account.cancel(orderID: step["orderId"].text)
        case "marks":
            applyMarks(step, to: &account, label)
        case "close":
            let estimate = account.close(
                positionID: step["positionId"].text, share: decimal(step["share"]),
                markPrice: decimal(step["markPrice"]), rules: rules
            )
            let margin = DemoData.positions.first { $0.id == step["positionId"].text }?.margin ?? 0
            expectScaled(
                estimate.map { (margin * $0.share + $0.netPnL).cents }, expected["returned"], "\(label) returned")
            // The result after fees (v2.6): gross − close fee − the open fee of the closed share, each in cents.
            expectScaled(account.history.first?.amount, expected["netPnL"], "\(label) net")
        case "addMargin":
            account.addMargin(positionID: step["positionId"].text, amount: decimal(step["amount"]))
            let margin = account.positions.first { $0.id == step["positionId"].text }?.margin
            expectScaled(margin, expected["margin"], "\(label) margin")
        case "credit":
            account.addFunds(decimal(step["amount"]))
        case "debit":
            account.debit(decimal(step["amount"]))
        default:
            expect(step["op"].text, "a known op", label)
        }
    }

    func accountPreview(_ step: JSON, kind: OrderKind, price: String) -> OrderPreview {
        let ticket = OrderTicket(
            market: market(step["marketSymbol"].text, price: price),
            direction: direction(step["direction"]), kind: kind, leverage: step["leverage"].int ?? 1
        )
        return OrderPreview(ticket: ticket, amount: decimal(step["margin"]), rules: rules)
    }

    private func applyMarks(_ step: JSON, to account: inout DemoAccount, _ label: String) {
        let expected = step["expected"]
        let events = account.process(
            marks: step["marks"].object.mapValues { decimal($0) }, rules: rules,
            fillIDs: step["newPositionIds"].array.map(\.text)
        )
        expect(events.filled, expected["filled"].array.map(\.text), "\(label) filled")
        let ended = expected["ended"].array
        expect(events.triggered, ended.map { $0["positionId"].text }, "\(label) ended")
        let kinds: [String: ClosedSummary.Kind] = [
            "takeProfit": .takeProfit, "stopLoss": .stopLoss, "liquidated": .liquidated,
        ]
        for end in ended {
            let summary = account.closed[end["positionId"].text]
            expect(summary?.kind, kinds[end["kind"].text], "\(label) kind")
            expectScaled(summary?.price, end["price"], "\(label) price")
            expectScaled(summary?.result, end["result"], "\(label) result")
            expectScaled(summary?.returned, end["returned"], "\(label) returned")
        }
    }
}
