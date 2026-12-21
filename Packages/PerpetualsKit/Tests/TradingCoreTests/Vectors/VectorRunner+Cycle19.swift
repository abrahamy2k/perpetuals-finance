import Foundation

@testable import TradingCore

/// Brief 19 sections: pending writes, away events, Home delayed, the ticket side and the meter style.
extension VectorRunner {
    func runCycle19() {
        runPendingLifecycle()
        runPendingResolution()
        runPendingDuplicate()
        runAwayEvents()
        runHomeDelayed()
        runTicketSide()
        runMeterStyle()
    }

    // MARK: Helpers

    /// Seeded marks, so equity reads as the vectors read it.
    private func seededEquity(_ account: DemoAccount, marks: [String: Decimal] = [:]) -> Decimal {
        let snapshots = account.positions.compactMap { position -> PositionSnapshot? in
            guard let price = marks[position.marketSymbol] ?? DemoData.market(position.marketSymbol)?.price
            else { return nil }
            return position.snapshot(markPrice: price, rules: rules)
        }
        return account.equity(snapshots)
    }

    private func pendingKind(_ request: JSON, account: DemoAccount) -> PendingWrite.Kind? {
        switch request["kind"].text {
        case "open", "limit":
            let isLimit = request["orderType"].text == "limit"
            let preview = accountPreview(
                request, kind: isLimit ? .limit(price: decimal(request["entryPrice"])) : .market,
                price: request["entryPrice"].text)
            return .open(preview)
        case "close": return .close(positionID: request["positionId"].text, share: decimal(request["share"]))
        case "addMargin": return .addMargin(positionID: request["positionId"].text, amount: decimal(request["amount"]))
        case "cancel":
            let margin = account.orders.first { $0.id == request["orderId"].text }?.margin ?? decimal(request["amount"])
            return .cancel(orderID: request["orderId"].text, margin: margin)
        case "send":
            guard let address = ArbitrumAddress(request["address"].text) else { return nil }
            return .send(SendQuote(amount: decimal(request["amount"]), available: account.available, address: address))
        case "addFunds": return .addFunds(amount: decimal(request["amount"]))
        default: return nil
        }
    }

    // MARK: Sections

    private func runPendingLifecycle() {
        for item in vectors["pendingWrite"]["lifecycle"].array {
            let id = item["id"].text
            visit(id)
            let request = item["request"]
            var account = DemoAccount()
            if request["kind"].text == "cancel" {
                let ticket = OrderTicket(
                    market: market("SOL-USD", price: "180.00"), direction: .long, kind: .limit(price: 180), leverage: 5)
                account.place(
                    OrderPreview(ticket: ticket, amount: decimal(request["amount"]), rules: rules),
                    id: request["orderId"].text)
            }
            expectScaled(account.available, item["start"]["available"], "\(id) start")
            guard let kind = pendingKind(request, account: account) else {
                expect("unreadable request", "a request", id)
                continue
            }
            let write = account.beginPending(kind)
            let during = item["expected"]["during"]
            expectScaled(account.available, during["available"], "\(id) during available")
            expectScaled(account.held, during["held"], "\(id) during held")
            expectScaled(seededEquity(account), during["equity"], "\(id) during equity")
            let outcome = item["outcome"].text
            var banner: PendingResolution?
            if let resolved = PendingOutcome(rawValue: outcome) {
                banner = account.resolvePending(
                    write.id, outcome: resolved, markPrice: optionalDecimal(request["markPrice"]))
            } else {
                account.markStillChecking(write.id)
            }
            let after = item["expected"]["after"]
            expectScaled(account.available, after["available"], "\(id) after available")
            expectScaled(account.reserved, after["reserved"], "\(id) after reserved")
            expectScaled(account.held, after["held"], "\(id) after held")
            expectScaled(seededEquity(account), after["equity"], "\(id) after equity")
            expect(account.positions.count, after["positions"].int ?? -1, "\(id) positions")
            expect(account.pending.count, after["pending"].int ?? -1, "\(id) pending")
            if after.has("margin") {
                let margin = account.positions.first { $0.id == request["positionId"].text }?.margin
                expectScaled(margin, after["margin"], "\(id) margin")
            }
            let expectedBanner = item["expected"]["banner"]
            expect(banner?.bannerText, expectedBanner.isNull ? nil : expectedBanner["text"].string, "\(id) banner")
            expect(
                banner.map { $0.isConfirmation ? "confirmation" : "outcome" },
                expectedBanner.isNull ? nil : expectedBanner["kind"].string, "\(id) banner kind")
        }
    }

    private func runPendingResolution() {
        for item in vectors["pendingWrite"]["resolution"].array {
            let id = item["id"].text
            visit(id)
            let raw = item["rules"]
            let result = PendingResolver.resolve(
                rules: PendingResolver.Rules(
                    expiryMs: raw["expiryMs"].int ?? 0, lookupEveryMs: raw["lookupEveryMs"].int ?? 0,
                    stillCheckingAfterMs: raw["stillCheckingAfterMs"].int ?? 0,
                    slowLookupEveryMs: raw["slowLookupEveryMs"].int ?? 0),
                submittedAt: item["submittedAt"].int ?? 0, unknownAt: item["unknownAt"].int ?? 0,
                lookups: item["lookups"].array.compactMap { lookup in
                    PendingResolver.Answer(rawValue: lookup["answer"].text).map {
                        PendingResolver.Lookup(at: lookup["at"].int ?? 0, answer: $0)
                    }
                })
            let expected = item["expected"]
            expect(result.status.rawValue, expected["status"].text, "\(id) status")
            expect(result.at, expected["at"].int ?? -1, "\(id) at")
            expect(result.lookupEveryMs, expected["lookupEveryMs"].int, "\(id) lookupEveryMs")
        }
    }

    private func runPendingDuplicate() {
        for item in vectors["pendingWrite"]["duplicate"].array {
            let id = item["id"].text
            visit(id)
            var account = DemoAccount()
            for request in item["pending"].array {
                if let kind = pendingKind(request, account: account) { account.beginPending(kind) }
            }
            let candidate = item["candidate"]
            var verdict = "none"
            var notice: String?
            switch candidate["kind"].text {
            case "order":
                let isLimit = candidate["orderType"].text == "limit"
                let price = DemoData.market(candidate["marketSymbol"].text)?.price ?? 1
                var request = candidate
                request = .object(candidate.object.merging(["entryPrice": .string("\(price)")]) { $1 })
                let preview = accountPreview(
                    request, kind: isLimit ? .limit(price: price) : .market, price: "\(price)")
                if let duplicate = account.pendingDuplicate(of: preview) {
                    verdict = duplicate.isBlocked ? "blocked" : "warned"
                    notice = duplicate.text
                }
            case "positionWrite":
                verdict = account.isPaused(positionID: candidate["positionId"].text) ? "blocked" : "none"
            case "send":
                if let address = ArbitrumAddress(candidate["address"].text),
                    let text = account.pendingSendDuplicate(amount: decimal(candidate["amount"]), address: address)
                {
                    verdict = "blocked"
                    notice = text
                }
            default:
                break
            }
            expect(verdict, item["expected"]["verdict"].text, "\(id) verdict")
            expect(notice, item["expected"]["notice"].string, "\(id) notice")
        }
    }

    private func runAwayEvents() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        for item in vectors["awayEvent"].array {
            let id = item["id"].text
            visit(id)
            if item.has("positionId") {
                runAwayClose(item, id: id, now: now)
                continue
            }
            let state = item["riskiestState"].text
            let line: HomeOverview.SafetyLine? =
                state == "safe"
                ? nil
                : HomeOverview.SafetyLine(
                    positionID: "p", ticker: "DOGE", distanceText: "1.5% to liquidation",
                    state: state == "danger" ? .danger : .caution)
            let count = item["event"].int ?? (item["event"].bool == true ? 1 : 0)
            let age = Double(item["eventAgeHours"].int ?? 0) * 3_600
            let events = (0..<count).compactMap { index in
                AwayEvent(
                    positionID: "e\(index)",
                    summary: ClosedSummary(
                        kind: .takeProfit, marketSymbol: "SOL-USD", direction: .long, result: 0, returned: 0,
                        price: 1, margin: 1),
                    at: now.addingTimeInterval(-age))
            }
            let unseen = item["eventSeen"].bool == true ? [] : events.filter { $0.isUnseen(now: now) }
            let slot = HomeSlot.choose(line: line, unseen: unseen)
            let name: String =
                switch slot {
                case nil: "none"
                case .away?, .awayCount?: "away"
                case .risk(let risk)?: risk.state == .danger ? "danger" : "caution"
                }
            expect(name, item["expected"]["slot"].text, "\(id) slot")
            if item["expected"].has("homeLine") {
                expect(slot?.text, item["expected"]["homeLine"].string, "\(id) homeLine")
            }
        }
    }

    private func runAwayClose(_ item: JSON, id: String, now: Date) {
        var account = DemoAccount(now: now)
        var marks = Dictionary(uniqueKeysWithValues: DemoData.markets.map { ($0.symbol, $0.price) })
        for (symbol, value) in item["marks"].object { marks[symbol] = decimal(value) }
        let position = account.positions.first { $0.id == item["positionId"].text }
        account.process(marks: marks, rules: rules)
        let expected = item["expected"]
        guard let summary = account.closed[item["positionId"].text], let position,
            let event = AwayEvent(positionID: position.id, summary: summary, at: now)
        else {
            expect("not closed", expected["kind"].text, id)
            return
        }
        let kind: String =
            switch event.kind {
            case .liquidated: "liquidated"
            case .takeProfit: "takeProfit"
            case .stopLoss: "stopLoss"
            }
        expect(kind, expected["kind"].text, "\(id) kind")
        expect(
            event.kind == .liquidated
                ? NumberFormat.liquidationPrice(summary.price, direction: position.direction)
                : NumberFormat.price(summary.price), expected["price"].text, "\(id) price")
        let gross = TradingMath.unrealisedPnL(
            direction: position.direction, size: position.size, entryPrice: position.entryPrice,
            markPrice: summary.price)
        expect(
            event.kind == .liquidated ? nil : NumberFormat.signedDollars(gross.cents), expected["grossPnL"].string,
            "\(id) gross")
        // The close fee: margin + gross − what came back, each in cents.
        expect(
            event.kind == .liquidated ? nil : NumberFormat.dollars(position.margin + gross.cents - summary.returned),
            expected["fee"].string, "\(id) fee")
        expectScaled(summary.returned, expected["returned"], "\(id) returned")
        expectScaled(account.available, expected["available"], "\(id) available")
        expectScaled(seededEquity(account, marks: marks), expected["equity"], "\(id) equity")
        expect(event.bannerText, expected["banner"].text, "\(id) banner")
        expect(event.homeLineText, expected["homeLine"].text, "\(id) homeLine")
    }

    private func runHomeDelayed() {
        for item in vectors["homeDelayed"].array {
            let id = item["id"].text
            visit(id)
            let expected = item["expected"]
            if item.has("usedSymbols") {
                let used = item["usedSymbols"].array.map(\.text)
                let delayed = HomeDelayed.isDelayed(
                    staleSymbols: Set(item["staleSymbols"].array.map(\.text)),
                    feedFailed: item["feedError"].bool == true,
                    usedSymbols: Set(used))
                expect(delayed, expected["delayed"].bool ?? false, "\(id) delayed")
                let ages = item["readingAgeSeconds"].object.compactMapValues(\.int)
                expect(
                    HomeDelayed.age(usedSymbols: used, readingAge: ages, delayed: delayed), expected["ageSeconds"].int,
                    "\(id) age")
            } else {
                let state: RiskState = item["state"].text == "danger" ? .danger : .caution
                let line = HomeOverview.SafetyLine(
                    positionID: "p", ticker: item["ticker"].text,
                    distanceText: item["distance"].text + " to liquidation", state: state)
                let delayed = item["delayed"].bool == true
                expect(HomeDelayed.lineText(line, delayed: delayed), expected["text"].text, "\(id) text")
                expect(HomeDelayed.action(state: state, delayed: delayed), expected["action"].text, "\(id) action")
            }
        }
    }

    private func runTicketSide() {
        for item in vectors["ticketSide"].array {
            let id = item["id"].text
            visit(id)
            let raw = item["ticket"]
            let ticket = OrderTicket(
                market: market(
                    raw["market"].text, price: raw["marketPrice"].text, maxLeverage: raw["maxLeverage"].int ?? 1),
                direction: direction(raw["direction"]), kind: orderKind(raw["kind"]), amount: decimal(raw["amount"]),
                leverage: raw["leverage"].int ?? 1, autoClose: autoClose(raw["autoClose"]))
            let to: Direction = item["to"].text == "short" ? .short : .long
            let switched = TicketSide.switched(ticket, to: to)
            let expected = item["expected"]
            expectScaled(switched.ticket.amount, expected["amount"], "\(id) amount")
            expect(switched.ticket.leverage, expected["leverage"].int ?? -1, "\(id) leverage")
            let open = item["openSides"].object.compactMapValues(\.int)
            for (key, side) in [("before", ticket), ("after", switched.ticket)] {
                let preview = OrderPreview(ticket: side, amount: decimal(raw["amount"]), rules: rules)
                expect(
                    NumberFormat.liquidationPrice(preview.liquidationPrice, direction: side.direction),
                    expected[key]["liquidationPrice"].text, "\(id) \(key) liquidation")
                expect(
                    NumberFormat.riskPercent(preview.distanceToLiquidation),
                    expected[key]["distanceToLiquidation"].text,
                    "\(id) \(key) distance")
                expect(
                    open["\(raw["market"].text):\(side.direction.rawValue)"] ?? 0, expected[key]["openCount"].int ?? -1,
                    "\(id) \(key) openCount")
            }
            expect(switched.ticket.autoClose, autoClose(expected["autoClose"]), "\(id) autoClose")
            expect(switched.notice, expected["notice"].string, "\(id) notice")
        }
    }

    private func runMeterStyle() {
        for item in vectors["meterStyle"].array {
            let id = item["id"].text
            visit(id)
            let expected = item["expected"]
            if expected["safe"].object.isEmpty {
                for figure in expected.array { runNamedFigure(figure, id: id) }
                continue
            }
            for (key, state) in [("safe", RiskState.safe), ("caution", .caution), ("danger", .danger)] {
                let axes = MeterStyle.axes(state)
                expect(axes.width, expected[key]["wdth"].int ?? -1, "\(id) \(key) wdth")
                expect(axes.weight, expected[key]["wght"].int ?? -1, "\(id) \(key) wght")
            }
            expect(MeterStyle.stepMilliseconds, expected["stepMs"].int ?? -1, "\(id) step")
        }
    }

    private func runNamedFigure(_ figure: JSON, id: String) {
        let label = "\(id) \(figure["surface"].text) \(figure["case"].text)"
        let reading: (text: String, state: RiskState)?
        switch figure["case"].text {
        case "SOL $70 5X", "SOL $70 25X", "BTC $70 80X":
            let parts = figure["case"].text.split(separator: " ")
            let symbol = "\(parts[0])-USD"
            let leverage = Int(parts[2].dropLast()) ?? 1
            reading = DemoData.market(symbol).map { market in
                let preview = OrderPreview(
                    ticket: OrderTicket(market: market, direction: .long, leverage: leverage), amount: 70, rules: rules)
                return (NumberFormat.riskPercent(preview.distanceToLiquidation), preview.assessment.state)
            }
        default:
            let amount: Decimal =
                figure["case"].text.contains("$27") ? 27 : figure["case"].text.contains("$171") ? 171 : 0
            reading = definedPosition("demo-doge-long").map { doge in
                let snapshot: PositionSnapshot
                if amount > 0,
                    case .valid(let result) = AddMarginState.evaluate(
                        doge, amount: amount, available: 1_000_000, markPrice: .exact("0.2150"), rules: rules)
                {
                    snapshot = result.after
                } else {
                    snapshot = doge.snapshot(markPrice: .exact("0.2150"), rules: rules)
                }
                return (NumberFormat.riskPercent(snapshot.risk.distanceToLiquidation), snapshot.assessment.state)
            }
        }
        expect(reading?.text, figure["figure"].string, "\(label) figure")
        expect(reading.map { name($0.state) }, figure["state"].string, "\(label) state")
    }
}
