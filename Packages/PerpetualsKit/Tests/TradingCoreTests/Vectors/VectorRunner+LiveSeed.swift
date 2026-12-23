import Foundation

@testable import TradingCore

/// The opening account on the venue's prices, and the states every leverage gives under the venue's limits.
extension VectorRunner {
    private var saved: [String: LiveMarket] {
        Dictionary(uniqueKeysWithValues: SavedMarkets.load().map { ($0.id, $0) })
    }

    private func market(_ symbol: String, at mark: Decimal, _ rule: VenueMarginRule) -> LiveMarket? {
        saved[symbol].map {
            LiveMarket(
                listing: $0.listing, markPrice: mark, change24h: nil, maxLeverage: rule.maxLeverage, margin: rule)
        }
    }

    /// The saved markets at a case's marks; one without a mark is missing.
    private func markets(_ marks: JSON, limits: JSON = .null) -> (String) -> LiveMarket? {
        { [saved] symbol in
            guard let known = saved[symbol], let mark = marks[symbol].string else { return nil }
            return LiveMarket(
                listing: known.listing, markPrice: .exact(mark), change24h: nil,
                maxLeverage: limits[symbol].int ?? known.maxLeverage, margin: known.margin)
        }
    }

    private func snapshots(_ account: DemoAccount, on market: (String) -> LiveMarket?) -> [PositionSnapshot] {
        account.positions.compactMap { position in
            market(position.marketSymbol).map { position.snapshot(markPrice: $0.markPrice, rules: $0.rules) }
        }
    }

    func runLiveSeed() {
        let seed = vectors["liveSeed"]
        for item in seed["positions"].array { runSeededPosition(item, marks: seed["account"]["marks"]) }
        runSeededAccount(seed["account"])
        for item in seed["placed"].array { runPlaced(item) }
        for item in seed["cannotStart"].array {
            let id = item["id"].text
            visit(id)
            let market = markets(item["marks"], limits: item["maxLeverage"])
            expect(OpeningPositions.placed(on: market, doge: .caution) == nil, item["expected"]["positions"].isNull, id)
        }
        for item in seed["history"].array { runSeededHistory(item) }
    }

    private func runSeededPosition(_ item: JSON, marks: JSON) {
        let id = item["id"].text
        visit(id)
        let others = markets(marks)
        guard let own = market(item["marketSymbol"].text, at: decimal(item["markPrice"]), venueRule(item)),
            let position = OpeningPositions.placed(on: { $0 == own.id ? own : others($0) }, doge: .caution)?
                .first(where: { $0.id == item["positionId"].text })
        else { return expect("placed", "not placed", id) }
        let expected = item["expected"]
        expect(position.direction, direction(item["direction"]), id)
        expect(position.leverage, item["leverage"].int ?? 0, id)
        expect(position.margin, decimal(item["margin"]), id)
        expect(position.size, decimal(item["size"]), id)
        expect(position.entryPrice, decimal(expected["entryPrice"]["value"]), id)
        expect(NumberFormat.price(position.entryPrice), expected["entryPrice"]["display"].text, id)
        expect(position.autoClose, autoClose(expected["autoClose"]), id)
        let snapshot = position.snapshot(markPrice: own.markPrice, rules: own.rules)
        checkVenueReading(snapshot, expected, id)
        expectScaled(snapshot.largestLoss, expected["largestLoss"], "\(id) largest loss")
        expectFigures(
            [
                Figure(
                    key: "unrealisedPnL", value: snapshot.unrealisedPnL,
                    shown: NumberFormat.signedDollars(snapshot.unrealisedPnL)),
                Figure(
                    key: "returnOnMargin", value: snapshot.returnOnMargin,
                    shown: NumberFormat.signedPercent(snapshot.returnOnMargin)),
            ], expected, id)
    }

    private func checkVenueReading(_ snapshot: PositionSnapshot, _ expected: JSON, _ id: String) {
        let risk = snapshot.risk
        expectFigures(
            [
                Figure(
                    key: "liquidationPrice", value: snapshot.liquidationPrice,
                    shown: NumberFormat.liquidationPrice(
                        snapshot.liquidationPrice, direction: snapshot.position.direction)),
                Figure(
                    key: "distanceToLiquidation", value: risk.distanceToLiquidation,
                    shown: NumberFormat.riskPercent(risk.distanceToLiquidation)),
                Figure(key: "bufferLeft", value: risk.bufferLeft, shown: NumberFormat.bufferPercent(risk.bufferLeft)),
            ], expected, id)
        expect(name(snapshot.assessment.state), expected["state"].text, id)
        expect(snapshot.assessment.reason?.rawValue, expected["reason"].string, id)
    }

    private func runSeededAccount(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let market = markets(item["marks"])
        guard let account = DemoAccount.opening(on: market, doge: .caution) else {
            return expect("placed", "not placed", id)
        }
        let summary = account.account.summary(of: snapshots(account, on: market))
        let expected = item["expected"]
        expect(summary.available, decimal(expected["available"]), id)
        expect(summary.marginInPositions, decimal(expected["marginInPositions"]), id)
        expect(NumberFormat.signedDollars(summary.unrealisedPnL), expected["unrealisedDisplay"].text, id)
        expect(NumberFormat.dollars(summary.equity), expected["equityDisplay"].text, id)
        expect(account.orders.count, expected["orders"].int ?? -1, id)
    }

    private func runPlaced(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let market = markets(item["marks"])
        guard let account = DemoAccount.opening(on: market, doge: .caution) else {
            return expect("placed", "not placed", id)
        }
        let shown = snapshots(account, on: market)
        let expected = item["expected"]
        expect(shown.count, expected["positions"].array.count, id)
        for (snapshot, wanted) in zip(shown, expected["positions"].array) {
            let position = snapshot.position
            expect(position.id, wanted["positionId"].text, id)
            expect(position.entryPrice, decimal(wanted["entryPrice"]), id)
            expect(
                NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: position.direction),
                wanted["liquidationDisplay"].text, id)
            expect(
                NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation), wanted["distanceDisplay"].text, id)
            expect(name(snapshot.assessment.state), wanted["state"].text, id)
            expect(NumberFormat.signedDollars(snapshot.unrealisedPnL), wanted["pnlDisplay"].text, id)
        }
        expect(account.account.summary(of: shown).equity.cents, decimal(expected["equity"]), id)
    }

    private func runSeededHistory(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let rows = ["h-sol", "h-eth", "h-xrp", "h-trx", "h-funding", "h-funds"]
        let rules = TradingRules(maintenanceMarginRate: 0, feeRate: decimal(item["feeRate"]), minimumMargin: 10)
        let history = DemoData.history(rules: rules, positions: DemoData.positions)
        guard let index = rows.firstIndex(of: item["historyId"].text) else { return expect("a row", "none", id) }
        let entry = history[index]
        let expected = item["expected"]
        let shown =
            if case .opened(_, _, let size, _) = entry.kind { NumberFormat.dollars(size) } else {
                NumberFormat.signedDollars(entry.amount)
            }
        expect(shown, expected["value"].text, id)
        guard !expected["wallet"].isNull else { return }
        expect(entry.cash?.value, expected["wallet"]["display"].string, id)
        expect(entry.cash?.note, expected["wallet"]["note"].string, id)
    }

    func runVenueStates() {
        for item in vectors["venueStates"]["fresh"].array { runFreshStates(item) }
        for item in vectors["venueStates"]["addMargin"].array { runVenueAddMargin(item) }
    }

    private func runFreshStates(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        guard let market = market(item["marketSymbol"].text, at: decimal(item["markPrice"]), venueRule(item)) else {
            return expect("a market", "none", id)
        }
        let previews = (1...market.maxLeverage).compactMap { leverage in
            TicketValidator.evaluate(
                OrderTicket(
                    market: market.market, direction: direction(item["direction"]), kind: .market,
                    amount: decimal(item["margin"]), amountMode: .margin, leverage: leverage, autoClose: .none),
                available: 1_000_000, rules: market.rules
            ).preview
        }
        let states = previews.map { name($0.assessment.state) }
        let distances = previews.map { NumberFormat.riskPercent($0.distanceToLiquidation) }
        func from(_ state: String) -> Int? { states.firstIndex(of: state).map { $0 + 1 } }
        let expected = item["expected"]
        expect(states, expected["states"].array.map(\.text), id)
        expect(distances, expected["distances"].array.map(\.text), id)
        expect(distances.count > 4 ? distances[4] : nil, expected["at5X"].string, id)
        expect(distances.last, expected["atMaximum"].string, id)
        expect(from("caution"), expected["cautionFrom"].int, id)
        expect(from("danger"), expected["dangerFrom"].int, id)
    }

    private func runVenueAddMargin(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let rules = TradingRules.live(margin: venueRule(item))
        let mark = decimal(item["markPrice"])
        let size = decimal(item["size"])
        let position = Position(
            id: item["positionId"].text, marketSymbol: item["marketSymbol"].text,
            direction: direction(item["direction"]), leverage: 10, margin: decimal(item["margin"]), size: size,
            entryPrice: decimal(item["entryPrice"]))
        let expected = item["expected"]
        let chips = AddMarginChips.chips(position, markPrice: mark, rules: rules)
        expect(chips.map { "\($0.title) $\($0.amount)" }, expected["order"].array.map(\.text), id)
        for step in ["now", "leaveDanger", "reachSafe"] {
            let wanted = expected[step]
            var added = position
            added.margin += decimal(wanted["amount"])
            let snapshot = added.snapshot(markPrice: mark, rules: rules)
            expect(added.margin, decimal(wanted["margin"]), id)
            expect(
                NumberFormat.effectiveLeverage(snapshot.effectiveLeverage), wanted["effectiveLeverage"].text, id)
            checkVenueReading(snapshot, wanted, id)
        }
    }
}
