import Foundation

@testable import TradingCore

/// The `live` section: the venue's maintenance rule, fees, market list, movers, feed states,
/// reconnect delays, liquidation across a Stale gap and the day high.
extension VectorRunner {
    func runLive() {
        let live = vectors["live"]
        expect(TradingRules.liveFeeRate, decimal(live["rules"]["feeRate"]), "live rules fee rate")
        expect(FeedStateMachine.staleAfter, Int64(live["rules"]["staleAfterMs"].int ?? 0), "live rules stale after")
        for item in live["maintenanceRate"].array {
            visit(item["id"].text)
            let tier = MarginTier(lowerBound: 0, maxLeverage: item["maxLeverage"].int ?? 1)
            expectScaled(tier.maintenanceRate, item["expected"], item["id"].text)
        }
        for item in live["fee"].array {
            visit(item["id"].text)
            let fee = TradingMath.fee(notional: decimal(item["notional"]), rate: TradingRules.liveFeeRate)
            expectScaled(fee, item["expected"], item["id"].text)
        }
        runLiveTiers(live["tiers"].array)
        runLiveLiquidation(live["liquidation"].array + live["tieredLiquidation"].array)
        runLiveRememberedLeverage(live["rememberedLeverage"].array)
        runLiveMarkets(live["markets"].array)
        runLiveMovers(live["movers"].array)
        runLiveStale(live["stale"].array)
        for item in live["backoff"].array {
            visit(item["id"].text)
            let delay = ReconnectBackoff.delaySeconds(attempt: item["attempt"].int ?? 0) * 1_000
            expect(delay, item["expectedMs"].int ?? -1, item["id"].text)
        }
        runLiveGaps(live["gap"].array)
        for item in live["high24h"].array {
            visit(item["id"].text)
            let high = LiveMarkets.high24h(item["candles"].array.map(candle))
            expect(high, optionalDecimal(item["expected"]), item["id"].text)
        }
    }

    func venueRule(_ item: JSON) -> VenueMarginRule {
        let tiers = item["tiers"].array.map {
            MarginTier(lowerBound: decimal($0["lowerBound"]), maxLeverage: $0["maxLeverage"].int ?? 1)
        }
        return VenueMarginRule(maxLeverage: item["maxLeverage"].int ?? 1, tiers: tiers)
    }

    private func runLiveLiquidation(_ cases: [JSON]) {
        for item in cases {
            let id = item["id"].text
            visit(id)
            let rules = TradingRules.live(margin: venueRule(item))
            let direction = direction(item["direction"])
            let entry = decimal(item["entryPrice"])
            let margin = decimal(item["margin"])
            let size = decimal(item["size"])
            let price = rules.liquidationPrice(direction: direction, entryPrice: entry, margin: margin, size: size)
            let expected = item["expected"]
            expectScaled(price, expected["liquidationPrice"], "\(id) liquidation price")
            let shown = price > 0 ? NumberFormat.liquidationPrice(price, direction: direction) : nil
            expect(shown, expected["display"].string, "\(id) display")
            let loss = rules.largestLoss(direction: direction, entryPrice: entry, margin: margin, size: size)
            expectScaled(loss, expected["largestLoss"], "\(id) largest loss")
            if let tierLeverage = expected["tierMaxLeverage"].int {
                let rule = venueRule(item)
                let venue = rule.liquidation(direction: direction, entryPrice: entry, margin: margin, size: size)
                expect(rule.tiers[venue.tierIndex].maxLeverage, tierLeverage, "\(id) tier")
            }
        }
    }

    private func runLiveTiers(_ cases: [JSON]) {
        for item in cases {
            let id = item["id"].text
            visit(id)
            let rule = venueRule(item)
            if item.has("positionValue") {
                let margin = rule.maintenanceMargin(atValue: decimal(item["positionValue"]))
                expectScaled(margin, item["expected"], scale: 2, id)
                continue
            }
            let expected = item["expected"].array
            expect(rule.tiers.map(\.maxLeverage), expected.map { $0["maxLeverage"].int ?? 0 }, "\(id) tiers")
            for (index, tier) in expected.enumerated() where index < rule.tiers.count {
                expectScaled(rule.tiers[index].maintenanceRate, tier["rate"], "\(id) rate \(index)")
                expectScaled(rule.deductions[index], tier["deduction"], scale: 2, "\(id) deduction \(index)")
            }
        }
    }

    private func runLiveRememberedLeverage(_ cases: [JSON]) {
        for item in cases {
            visit(item["id"].text)
            let maximum = item["maxLeverage"].int ?? 1
            let leverage = OrderTicket.rememberedLeverage(
                last: item["lastLeverage"].int,
                rules: .live(margin: VenueMarginRule(maxLeverage: maximum)),
                maximum: maximum
            )
            expect(leverage, item["expected"].int ?? -1, item["id"].text)
        }
    }

    /// Builds a venue snapshot from the case's universe. A context without `markPx` gets a usable mark.
    private func snapshot(_ universe: [JSON]) -> VenueSnapshot? {
        let assets: [[String: Any]] = universe.map { entry in
            var asset: [String: Any] = ["name": entry["name"].text, "maxLeverage": entry["maxLeverage"].int ?? 10]
            if let delisted = entry["isDelisted"].bool { asset["isDelisted"] = delisted }
            return asset
        }
        let contexts: [[String: Any]] = universe.map { entry in
            var context: [String: Any] = [:]
            if !entry.has("markPx") {
                context["markPx"] = "1"
            } else if let mark = entry["markPx"].string {
                context["markPx"] = mark
            } else {
                context["markPx"] = NSNull()
            }
            if let previous = entry["prevDayPx"].string { context["prevDayPx"] = previous }
            return context
        }
        let body: [Any] = [["universe": assets], contexts]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        return try? JSONDecoder().decode(VenueSnapshot.self, from: data)
    }

    private func runLiveMarkets(_ cases: [JSON]) {
        for item in cases {
            visit(item["id"].text)
            let listed = snapshot(item["universe"].array).map { LiveMarkets.listed(in: $0).map(\.id) }
            expect(listed, item["expected"].array.map(\.text), item["id"].text)
        }
    }

    private func runLiveMovers(_ cases: [JSON]) {
        for item in cases {
            let id = item["id"].text
            visit(id)
            let markets = snapshot(item["markets"].array).map { LiveMarkets.listed(in: $0) } ?? []
            let ranked = LiveMarkets.gainersAndLosers(markets)
            expect(ranked.gainers.map(\.listing.baseAsset), item["expected"]["gainers"].array.map(\.text), id)
            expect(ranked.losers.map(\.listing.baseAsset), item["expected"]["losers"].array.map(\.text), id)
        }
    }

    private func runLiveStale(_ cases: [JSON]) {
        for item in cases {
            let id = item["id"].text
            visit(id)
            var feed = FeedStateMachine(symbols: ["X"])
            for (index, step) in item["steps"].array.enumerated() {
                let time = Int64(step["at"].int ?? 0)
                let events: [FeedEvent]
                switch step["event"].text {
                case "mark": events = feed.receiveMark(1, symbol: "X", at: time)
                case "close": events = feed.socketClosed()
                default: events = feed.advance(to: time)
                }
                let label = "\(id) step \(index + 1)"
                let status = feed["X"]?.status == .stale ? "stale" : "live"
                expect(status, step["expected"].text, label)
                if let since = step["staleSince"].int {
                    expect(events, [.stale(symbol: "X", since: Int64(since))], label)
                }
                if let from = step["restoredFrom"].int {
                    let gap = StaleGap(staleSince: Int64(from), restoredAt: time, firstRestoredMark: 1)
                    expect(events, [.restored(symbol: "X", gap: gap)], label)
                }
            }
        }
    }

    private func runLiveGaps(_ cases: [JSON]) {
        for item in cases {
            let id = item["id"].text
            visit(id)
            let gap = StaleGap(
                staleSince: Int64(item["staleSince"].number ?? 0),
                restoredAt: Int64(item["restoredAt"].number ?? 0),
                firstRestoredMark: decimal(item["firstRestoredMark"]),
                candles: item["candles"].array.map(candle)
            )
            let outcome = try? StaleGapCheck.liquidationDuringGap(
                direction: direction(item["direction"]),
                liquidationPrice: decimal(item["liquidationPrice"]),
                gap: gap
            )
            let expected = item["expected"]
            let wanted: GapOutcome =
                expected["liquidated"].bool == true
                ? .liquidated(
                    price: decimal(expected["price"]),
                    at: Int64(expected["at"].number ?? 0),
                    basis: expected["basis"].text == "candle" ? .candle : .restoredMark
                )
                : .notLiquidated
            expect(outcome, wanted, id)
        }
    }

    private func candle(_ json: JSON) -> VenueCandle {
        VenueCandle(
            openTime: Int64(json["openTime"].number ?? 0),
            closeTime: Int64(json["closeTime"].number ?? 0),
            open: decimal(json["low"]),
            high: decimal(json["high"]),
            low: decimal(json["low"]),
            close: decimal(json["high"])
        )
    }
}
