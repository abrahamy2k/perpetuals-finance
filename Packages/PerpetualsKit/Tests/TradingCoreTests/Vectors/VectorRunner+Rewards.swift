import Foundation

@testable import TradingCore

extension VectorRunner {
    /// Rewards (flows.md §7): the four cards, then every scripted visit step by step. A step checks the balance, what
    /// is reserved and held, the reward it paid, the cards paid so far and its cash rows, newest first.
    func runRewards() {
        runRewardCards(vectors["rewards"]["cards"])
        runVisits(vectors["rewards"]["cases"].array)
    }

    /// Limits the price reaches, each settled against its own fee.
    func runLimitFees() {
        runVisits(vectors["limitFee"].array)
    }

    private func runVisits(_ items: [JSON]) {
        for item in items {
            let id = item["id"].text
            visit(id)
            let ids = item["start"]["positionIds"].array.map(\.text)
            var account = DemoAccount(
                available: decimal(item["start"]["available"]),
                positions: DemoData.positions.filter { ids.contains($0.id) },
                history: [],
                paidRewards: Set(item["start"]["paid"].array.map(\.text))
            )
            expect(account.paidRewards.sorted(), item["start"]["paid"].array.map(\.text), "\(id) start paid")
            for (index, step) in item["steps"].array.enumerated() {
                let label = "\(id) step \(index + 1) \(step["op"].text)"
                let before = account.history.count
                applyReward(step, to: &account, label)
                let added = Array(account.history.prefix(account.history.count - before))
                expectRewardStep(account, added: added, step["expected"], label)
            }
        }
    }

    private func runRewardCards(_ cards: JSON) {
        let id = cards["id"].text
        visit(id)
        let expected = cards["expected"].array
        let symbols = expected.map { $0["marketSymbol"].text }
        let unpaid = rewardCards(paid: [])
        let paid = rewardCards(paid: Set(symbols))
        expect(unpaid.map { "\($0.ticker)-USD" }, symbols, "\(id) markets")
        expect(unpaid.map(\.amountText), expected.map { $0["cardAmount"].text }, "\(id) amounts")
        expect(paid.map(\.amountText), expected.map { $0["cardAmount"].text }, "\(id) amounts when paid")
        expect(unpaid.map(\.title), expected.map { $0["unpaid"].text }, "\(id) unpaid")
        expect(paid.map(\.title), expected.map { $0["paid"].text }, "\(id) paid")
        for card in expected {
            let symbol = card["marketSymbol"].text
            expectScaled(HomeOverview.rewardAmount(for: symbol), card["amount"], "\(id) \(symbol)")
        }
    }

    private func rewardCards(paid: Set<String>) -> [HomeOverview.Reward] {
        HomeOverview(
            account: DemoData.account, positions: [], markets: HomeOverview.demoMarkets(.standard), rules: rules,
            paidRewards: paid
        ).rewards
    }

    private func applyReward(_ step: JSON, to account: inout DemoAccount, _ label: String) {
        switch step["op"].text {
        case "open":
            account.open(
                accountPreview(step, kind: .market, price: step["entryPrice"].text), id: step["positionId"].text)
        case "placeLimit":
            let kind = OrderKind.limit(price: decimal(step["limitPrice"]))
            account.place(accountPreview(step, kind: kind, price: step["limitPrice"].text), id: step["orderId"].text)
        case "marks":
            let limits = account.process(
                marks: step["marks"].object.mapValues { decimal($0) }, rules: rules,
                fillIDs: step["newPositionIds"].array.map(\.text)
            ).limits
            let expected = step["expected"]
            guard expected.has("banners") else { return }
            expect(limits.map(\.text), expected["banners"].array.map(\.text), "\(label) banners")
            let filled = limits.filter { $0.positionID != nil }.map(\.orderID)
            expect(filled, expected["filled"].array.map(\.text), "\(label) filled")
            let cancelled = limits.filter { $0.positionID == nil }.map(\.orderID)
            expect(cancelled, expected["cancelled"].array.map(\.text), "\(label) cancelled")
        case "close":
            account.close(
                positionID: step["positionId"].text, share: decimal(step["share"]),
                markPrice: decimal(step["markPrice"]), rules: rules)
        case "hold":
            let request = step["request"]
            let preview = accountPreview(request, kind: .market, price: request["entryPrice"].text)
            account.beginPending(.open(preview), id: step["pendingId"].text)
        case "resolve":
            let pendingID = step["pendingId"].text
            if step["outcome"].text == "stillChecking" {
                account.markStillChecking(pendingID)
            } else if let outcome = PendingOutcome(rawValue: step["outcome"].text) {
                account.resolvePending(pendingID, outcome: outcome, rules: rules)
            } else {
                expect(step["outcome"].text, "a known outcome", label)
            }
        default:
            expect(step["op"].text, "a known op", label)
        }
    }

    private func expectRewardStep(
        _ account: DemoAccount, added: [ActivityEntry], _ expected: JSON, _ label: String
    ) {
        expectScaled(account.available, expected["available"], "\(label) available")
        expect(NumberFormat.dollars(account.available), expected["availableDisplay"].text, "\(label) display")
        expectScaled(account.reserved, expected["reserved"], "\(label) reserved")
        expectScaled(account.held, expected["held"], "\(label) held")
        expect(account.positions.count, expected["positions"].int ?? -1, "\(label) positions")
        expect(account.orders.count, expected["orders"].int ?? -1, "\(label) orders")

        let rewards = added.filter { $0.kind == .reward }
        expect(
            rewards.map { "\($0.marketSymbol ?? "") \($0.amount.cents)" },
            expected["rewards"].array.map { "\($0["marketSymbol"].text) \(decimal($0["amount"]).cents)" },
            "\(label) rewards")
        expect(rewards.allSatisfy { $0.positionID == nil }, true, "\(label) no position on a reward")

        let paid = expected["paid"].array.map(\.text)
        expect(account.paidRewards.sorted(), paid.sorted(), "\(label) paid")
        expect(
            rewardCards(paid: account.paidRewards).filter(\.isPaid).map { "\($0.ticker)-USD" }.sorted(), paid.sorted(),
            "\(label) cards")

        let rows = added.compactMap(\.cash)
        expect(
            rows.map { [$0.title, $0.value, $0.note ?? ""] },
            expected["cashMoves"].array.map { [$0["title"].text, $0["display"].text, $0["note"].text] },
            "\(label) cash rows")
        expect(
            added.compactMap { $0.cashMove?.amount.cents },
            expected["cashMoves"].array.map { decimal($0["amount"]).cents }, "\(label) cash amounts")
    }
}
