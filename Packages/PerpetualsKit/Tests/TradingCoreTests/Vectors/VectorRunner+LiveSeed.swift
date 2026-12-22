import Foundation

@testable import TradingCore

/// `liveSeed`: the account a visit starts with, placed around a price. `venueStates`: where Caution and Danger start
/// under the venue's rules.
extension VectorRunner {
    func runLiveSeed() {
        let seed = vectors["liveSeed"]
        runSeededPositions(seed["positions"].array)
        runSeededAccount(seed["account"])
        for item in seed["placed"].array { runPlaced(item) }
        for item in seed["cannotStart"].array {
            visit(item["id"].text)
            let limits = item["maxLeverage"].object.mapValues { $0.int ?? 1 }
            let markets = seededMarkets(item["marks"], limits: limits)
            expect(ExamplePositions.placed(on: markets) == nil, item["expected"]["positions"].isNull, item["id"].text)
        }
        runSeededHistory(seed["history"].array)
    }

    /// The saved markets at the marks of a case, with its limits when it gives them.
    private func seededMarkets(_ marks: JSON, limits: [String: Int] = [:]) -> [LiveMarket] {
        SavedPrices.markets.compactMap { market in
            guard let mark = marks.object[market.id] else { return nil }
            let limit = limits[market.id] ?? market.maxLeverage
            return LiveMarket(
                listing: market.listing, markPrice: decimal(mark), change24h: nil, maxLeverage: limit,
                margin: limit == market.maxLeverage ? market.margin : VenueMarginRule(maxLeverage: limit))
        }
    }

    private func runSeededPositions(_ cases: [JSON]) {
        let placed = ExamplePositions.placed(on: SavedPrices.markets) ?? []
        for item in cases {
            let id = item["id"].text
            visit(id)
            guard let position = placed.first(where: { $0.id == item["positionId"].text }),
                let market = SavedPrices.markets.first(where: { $0.id == item["marketSymbol"].text })
            else {
                expect("not placed", item["positionId"].text, id)
                continue
            }
            expect(market.margin, venueRule(item), "\(id) rule")
            expectScaled(market.markPrice, item["markPrice"], "\(id) mark")
            expect(position.leverage, item["leverage"].int ?? 0, "\(id) leverage")
            expect(position.direction, direction(item["direction"]), "\(id) direction")
            expectScaled(position.margin, item["margin"], "\(id) margin")
            expectScaled(position.size, item["size"], "\(id) size")
            let snapshot = position.snapshot(markPrice: market.markPrice, rules: market.rules)
            let expected = item["expected"]
            expectReading(snapshot, expected, id)
            expectFigures(
                [
                    Figure(
                        key: "entryPrice", value: position.entryPrice, shown: NumberFormat.price(position.entryPrice)),
                    Figure(
                        key: "unrealisedPnL", value: snapshot.unrealisedPnL,
                        shown: NumberFormat.signedDollars(snapshot.unrealisedPnL)),
                    Figure(
                        key: "returnOnMargin", value: snapshot.returnOnMargin,
                        shown: NumberFormat.signedPercent(snapshot.returnOnMargin)),
                ], expected, id)
            expectScaled(snapshot.largestLoss, expected["largestLoss"], "\(id) largestLoss")
            expect(position.autoClose, autoClose(expected["autoClose"]), "\(id) autoClose")
        }
    }

    private func expectReading(_ snapshot: PositionSnapshot, _ expected: JSON, _ id: String) {
        expectFigures(
            [
                Figure(
                    key: "liquidationPrice", value: snapshot.liquidationPrice,
                    shown: NumberFormat.liquidationPrice(
                        snapshot.liquidationPrice, direction: snapshot.position.direction)),
                Figure(
                    key: "distanceToLiquidation", value: snapshot.risk.distanceToLiquidation,
                    shown: NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation)),
                Figure(
                    key: "bufferLeft", value: snapshot.risk.bufferLeft,
                    shown: NumberFormat.bufferPercent(snapshot.risk.bufferLeft)),
            ], expected, id)
        expect(name(snapshot.assessment.state), expected["state"].text, "\(id) state")
        expect(snapshot.assessment.reason?.rawValue, expected["reason"].string, "\(id) reason")
    }

    private func runSeededAccount(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let markets = seededMarkets(item["marks"])
        let expected = item["expected"]
        guard let account = DemoAccount.examples(on: markets) else { return expect("no account", "", id) }
        let snapshots = valued(account, on: markets)
        let result = snapshots.reduce(Decimal(0)) { $0 + $1.unrealisedPnL }
        expectScaled(account.available, expected["available"], "\(id) available")
        expectScaled(account.positions.reduce(0) { $0 + $1.margin }, expected["marginInPositions"], "\(id) margin")
        expectScaled(result, expected["unrealisedPnL"], scale: 2, "\(id) unrealised")
        expect(NumberFormat.signedDollars(result), expected["unrealisedDisplay"].text, "\(id) unrealised")
        expectScaled(account.equity(snapshots), expected["equity"], scale: 2, "\(id) equity")
        expect(NumberFormat.dollars(account.equity(snapshots)), expected["equityDisplay"].text, "\(id) equity")
        expect(account.orders.count, expected["orders"].int ?? -1, "\(id) orders")
    }

    private func valued(_ account: DemoAccount, on markets: [LiveMarket]) -> [PositionSnapshot] {
        account.positions.compactMap { position in
            markets.first { $0.id == position.marketSymbol }.map {
                position.snapshot(markPrice: $0.markPrice, rules: $0.rules)
            }
        }
    }

    private func runPlaced(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let markets = seededMarkets(item["marks"])
        guard let account = DemoAccount.examples(on: markets) else { return expect("no account", "", id) }
        let snapshots = valued(account, on: markets)
        let expected = item["expected"]["positions"].array
        expect(snapshots.map(\.position.id), expected.map { $0["positionId"].text }, "\(id) order")
        for (snapshot, want) in zip(snapshots, expected) {
            let position = snapshot.position
            let label = "\(id) \(position.id)"
            expectScaled(position.entryPrice, want["entryPrice"], "\(label) entry")
            expect(
                NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: position.direction),
                want["liquidationDisplay"].text, "\(label) liquidation")
            expect(
                NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation), want["distanceDisplay"].text,
                "\(label) distance")
            expect(name(snapshot.assessment.state), want["state"].text, "\(label) state")
            expect(NumberFormat.signedDollars(snapshot.unrealisedPnL), want["pnlDisplay"].text, "\(label) result")
        }
        expectScaled(account.equity(snapshots), item["expected"]["equity"], scale: 2, "\(id) equity")
    }

    private func runSeededHistory(_ cases: [JSON]) {
        let entries = [
            "h-sol": "demo-activity-1", "h-eth": "demo-activity-2", "h-xrp": "demo-activity-3",
            "h-trx": "demo-activity-4", "h-funding": "demo-activity-5", "h-funds": "demo-activity-6",
        ]
        let history = DemoAccount.examples(on: SavedPrices.markets)?.history ?? []
        for item in cases {
            let id = item["id"].text
            visit(id)
            let expected = item["expected"]
            guard let entry = history.first(where: { $0.id == entries[item["historyId"].text] }) else {
                expect("no row", item["historyId"].text, id)
                continue
            }
            expect(ActivityEntry.placeText(entry), expected["detail"].text, "\(id) detail")
            let value: String =
                if case .opened(_, _, let size, _) = entry.kind {
                    NumberFormat.dollars(size)
                } else {
                    NumberFormat.signedDollars(entry.amount)
                }
            expect(value, expected["value"].text, "\(id) value")
            expect(entry.note, expected["note"].string, "\(id) note")
            let wallet = expected["wallet"]
            guard !wallet.isNull else { continue }
            expect(entry.cash?.value, wallet["display"].string, "\(id) wallet")
            expect(entry.cash?.note, wallet["note"].string, "\(id) wallet note")
        }
    }

    // MARK: Venue states

    func runVenueStates() {
        for item in vectors["venueStates"]["fresh"].array { runFreshStates(item) }
        for item in vectors["venueStates"]["addMargin"].array { runVenueAddMargin(item) }
    }

    /// Every leverage of a market, from 1X to its maximum, for a new position.
    private func runFreshStates(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let maximum = item["maxLeverage"].int ?? 1
        let market = market(item["marketSymbol"].text, price: item["markPrice"].text, maxLeverage: maximum)
        let readings = (1...maximum).map {
            LeverageReading(
                market: market, direction: direction(item["direction"]), leverage: $0,
                margin: decimal(item["margin"]), rules: .live(margin: venueRule(item)))
        }
        let expected = item["expected"]
        expect(readings.map { name($0.state) }, expected["states"].array.map(\.text), "\(id) states")
        let distances = expected["distances"].array.map(\.text)
        expect(distances.count, maximum, "\(id) count")
        for (reading, want) in zip(readings, distances) {
            expect(shown(reading, as: want), want, "\(id) distance at \(reading.leverage)X")
        }
        expect(readings.last.map { shown($0, as: distances.last) }, expected["atMaximum"].string, "\(id) maximum")
        if let atFive = expected["at5X"].string { expect(readings[4].distanceText, atFive, "\(id) at 5X") }
        expect(readings.first { $0.state != .safe }?.leverage, expected["cautionFrom"].int, "\(id) Caution from")
        expect(readings.first { $0.state == .danger }?.leverage, expected["dangerFrom"].int, "\(id) Danger from")
    }

    /// The distance as shown. 3X under a maximum of 3X is exactly 20% from liquidation; in 38 digits of a rate that
    /// never ends it lands on either side of the step, so a value within 1e-30 of a step may read as either.
    private func shown(_ reading: LeverageReading, as wanted: String?) -> String {
        let below = NumberFormat.riskPercent(reading.distance - .exact("0.000000000000000000000000000001"))
        return below == wanted ? below : reading.distanceText
    }

    private func runVenueAddMargin(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let rules = TradingRules.live(margin: venueRule(item))
        let position = Position(
            id: item["positionId"].text, marketSymbol: item["marketSymbol"].text,
            direction: direction(item["direction"]), leverage: 10, margin: decimal(item["margin"]),
            size: decimal(item["size"]), entryPrice: decimal(item["entryPrice"]))
        let mark = decimal(item["markPrice"])
        let expected = item["expected"]
        for step in ["now", "leaveDanger", "reachSafe"] {
            let want = expected[step]
            var after = position
            after.margin += decimal(want["amount"])
            let snapshot = after.snapshot(markPrice: mark, rules: rules)
            expectReading(snapshot, want, "\(id) \(step)")
            expectScaled(after.margin, want["margin"], "\(id) \(step) margin")
            expect(
                NumberFormat.effectiveLeverage(snapshot.effectiveLeverage), want["effectiveLeverage"].text,
                "\(id) \(step) leverage")
        }
        let chips = AddMarginChips.chips(position, markPrice: mark, rules: rules)
        expect(
            chips.map { "\($0.title) $\($0.amount)" }, expected["order"].array.map(\.text), "\(id) chips")
    }
}
