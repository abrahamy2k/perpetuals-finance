import Foundation

@testable import TradingCore

/// Answers that arrive late: the price of a late close, writes whose position or order ended first, and Home's
/// actions and caption when nothing is available.
extension VectorRunner {
    /// A late close uses the mark when it was sent, whatever the mark is at the answer.
    func runLateCloses() {
        for item in vectors["pendingWrite"]["lateClose"].array {
            let id = item["id"].text
            visit(id)
            var account = DemoAccount()
            expectScaled(account.available, item["start"]["available"], "\(id) start")
            guard let kind = pendingKind(item["request"], account: account),
                let outcome = PendingOutcome(rawValue: item["outcome"].text)
            else {
                expect("unreadable request", "a request", id)
                continue
            }
            let marks = item["marksAtAnswer"].object.mapValues { decimal($0) }
            let write = account.beginPending(kind)
            account.process(marks: marks, rules: rules)
            let expected = item["expected"]
            expect(PendingCopy.rowLine(write), expected["line"].text, "\(id) line")
            let before = account.available
            let resolution = account.resolvePending(write.id, outcome: outcome, rules: { _ in self.rules })
            expectScaled(account.available - before, expected["returned"], "\(id) returned")
            expectScaled(account.available, expected["available"], "\(id) available")
            expect(account.positions.count, expected["positions"].int ?? -1, "\(id) positions")
            expectScaled(seededEquity(account, marks: marks), expected["equity"], "\(id) equity")
            expectBanner(resolution, expected["banner"], id)
        }
    }

    /// The position or the order ended while the write was unknown: the write changes nothing.
    func runNothingLeft() {
        for item in vectors["pendingWrite"]["nothingLeft"].array {
            let id = item["id"].text
            visit(id)
            let request = item["request"]
            var account = DemoAccount()
            if request.has("order") {
                let order = request["order"]
                let price = order["entryPrice"].text
                account.place(
                    accountPreview(order, kind: .limit(price: decimal(order["entryPrice"])), price: price),
                    id: request["orderId"].text)
            }
            guard let kind = pendingKind(request, account: account),
                let outcome = PendingOutcome(rawValue: item["outcome"].text)
            else {
                expect("unreadable request", "a request", id)
                continue
            }
            let write = account.beginPending(kind)
            let marks = item["marksWhileUnknown"].object.mapValues { decimal($0) }
            let ended = item["ended"]
            let events = account.process(marks: marks, rules: rules, fillIDs: [ended["positionId"].text])
            expectEnding(ended, events: events, account: account, id: id)

            let during = item["expected"]["during"]
            expectScaled(account.available, during["available"], "\(id) during available")
            expectScaled(account.held, during["held"], "\(id) during held")

            let rowsBefore = Set(account.history.map(\.id))
            let resolution = account.resolvePending(write.id, outcome: outcome, rules: { _ in self.rules })
            let after = item["expected"]["after"]
            expectScaled(account.available, after["available"], "\(id) after available")
            expectScaled(account.held, after["held"], "\(id) after held")
            expectScaled(account.reserved, after["reserved"], "\(id) after reserved")
            expect(account.positions.count, after["positions"].int ?? -1, "\(id) positions")
            expectScaled(seededEquity(account, marks: marks), after["equity"], "\(id) after equity")
            expectBanner(resolution, item["expected"]["banner"], id)

            let added = account.history.filter { !rowsBefore.contains($0.id) }
            let rows = item["expected"]["rows"].array
            expect(added.count, rows.count, "\(id) rows")
            for (entry, row) in zip(added, rows) {
                var title: String?
                if case .notCompleted(let text) = entry.kind { title = text }
                expect(title, row["title"].text, "\(id) row title")
                expectScaled(entry.amount, row["amount"], "\(id) row amount")
                expect(NumberFormat.dollars(entry.amount), row["display"].text, "\(id) row display")
            }
        }
    }

    /// Home keeps its three actions and its caption while total equity is above zero.
    func runHomeActions() {
        for item in vectors["homeActions"].array {
            let id = item["id"].text
            visit(id)
            let kept = item["positionIds"].array.map(\.text)
            let home = HomeOverview(
                account: Account(available: decimal(item["available"])),
                positions: DemoAccount().positions.filter { kept.contains($0.id) },
                markets: HomeOverview.demoMarkets(.standard))
            let expected = item["expected"]
            expectScaled(home.equity, expected["equity"], "\(id) equity")
            expect(home.equityText, expected["equityDisplay"].text, "\(id) equity text")
            expect(home.actions.map(\.rawValue), expected["actions"].array.map(\.text), "\(id) actions")
            expect(home.availableText, expected["caption"].string, "\(id) caption")
        }
    }

    // MARK: Helpers

    private func expectBanner(_ resolution: PendingResolution?, _ banner: JSON, _ id: String) {
        expect(resolution?.bannerText, banner.isNull ? nil : banner["text"].string, "\(id) banner")
        let kind = resolution.flatMap { $0.bannerText == nil ? nil : $0.isConfirmation ? "confirmation" : "outcome" }
        expect(kind, banner.isNull ? nil : banner["kind"].string, "\(id) banner kind")
    }

    /// What ended while the write was unknown, as the shared marks make it happen.
    private func expectEnding(_ ended: JSON, events: DemoAccount.Events, account: DemoAccount, id: String) {
        let positionID = ended["positionId"].text
        if ended["kind"].text == "limitFilled" {
            expect(events.filled, [ended["orderId"].text], "\(id) filled")
            expect(account.positions.contains { $0.id == positionID }, true, "\(id) opened")
            return
        }
        let kinds: [String: ClosedSummary.Kind] = ["takeProfit": .takeProfit, "liquidated": .liquidated]
        expect(events.triggered, [positionID], "\(id) ended")
        expect(account.closed[positionID]?.kind, kinds[ended["kind"].text], "\(id) ended kind")
        expectScaled(account.closed[positionID]?.returned, ended["returned"], "\(id) ended returned")
    }
}
