import Foundation

@testable import TradingCore

/// The cash ledger, history results, the P2 chart scale and the context panel.
/// One cash ledger case: the Wallet row and available around it.
struct CashCase {
    let move: CashMove?
    let before: Decimal
    let after: Decimal
}

extension VectorRunner {
    func runLedgerAndChart() {
        runCashLedger()
        runHistoryResult()
        runChartScale()
        runTopMovers()
        runContextPanel()
        runCloseResult()
    }

    /// One result after fees for a close: the sheet's row and button, the history row and the summary.
    private func runCloseResult() {
        for item in vectors["closeResult"].array {
            let id = item["id"].text
            visit(id)
            let inputs = item["inputs"]
            let expected = item["expected"]
            guard let position = DemoData.positions.first(where: { $0.id == inputs["positionId"].text }) else {
                expect("no position", inputs["positionId"].text, id)
                continue
            }
            let estimate = position.snapshot(markPrice: decimal(inputs["markPrice"]), rules: rules)
                .closeEstimate(share: decimal(inputs["share"]), rules: rules)
            expectScaled(estimate.grossPnL.cents, expected["gross"], "\(id) gross")
            expectScaled(estimate.feeCents, expected["closeFee"], "\(id) closeFee")
            expectScaled(estimate.openFee.cents, expected["openFeeShare"], "\(id) openFeeShare")
            expectScaled(estimate.resultAfterFees, expected["result"], "\(id) result")
            expect(NumberFormat.signedDollars(estimate.resultAfterFees), expected["display"].text, "\(id) display")
            expect(estimate.confirmTitle, expected["button"].text, "\(id) button")
            expectScaled(estimate.feesOpenAndClose, expected["fees"], "\(id) fees")
            expect(
                "\(CloseEstimate.feesLabel) \(NumberFormat.dollars(estimate.feesOpenAndClose))",
                expected["feesRow"].text,
                "\(id) feesRow")
            expectScaled(estimate.cashBack, expected["returned"], "\(id) returned")
            expect(NumberFormat.dollars(estimate.cashBack), expected["returnedDisplay"].text, "\(id) returnedDisplay")
            // The account's history row (and the summary, on a full close) carry the same result.
            var account = DemoAccount()
            account.close(
                positionID: position.id, share: decimal(inputs["share"]), markPrice: decimal(inputs["markPrice"]),
                rules: rules)
            expectScaled(account.history.first?.amount, expected["result"], "\(id) history")
            if decimal(inputs["share"]) >= 1 {
                expectScaled(account.closed[position.id]?.result, expected["result"], "\(id) summary")
            }
        }
    }

    // MARK: Cash ledger

    private func runCashLedger() {
        for item in vectors["cashLedger"].array {
            let id = item["id"].text
            visit(id)
            let expected = item["expected"]
            if item["kind"].text == "walk" {
                runCashWalk(expected, id: id)
                continue
            }
            guard let result = cashCase(item) else {
                expect("unrun kind", item["kind"].text, id)
                continue
            }
            let move = result.move
            expectScaled(move?.amount, expected["amount"], "\(id) amount")
            expect(move.map { NumberFormat.signedDollars($0.amount) }, expected["display"].string, "\(id) display")
            expect(move?.note, expected["note"].string, "\(id) note")
            expectScaled(result.before, expected["availableBefore"], "\(id) before")
            expectScaled(result.after, expected["availableAfter"], "\(id) after")
        }
    }

    // One function per kind would read worse: each case is a few lines of setup.
    // swiftlint:disable:next cyclomatic_complexity function_body_length
    private func cashCase(_ item: JSON) -> CashCase? {
        let inputs = item["inputs"]
        let start = decimal(item["expected"]["availableBefore"])
        var account = DemoAccount(available: start, positions: DemoData.positions, history: [])
        let lastMove: (DemoAccount) -> CashMove? = { $0.history.first?.cashMove }
        switch item["kind"].text {
        case "open":
            // The seeded opens came before the reward cards, so the row is read with no reward left to pay.
            let cards = Set(HomeOverview.rewardOffers.map { "\($0.ticker)-USD" })
            account = DemoAccount(available: start, positions: [], history: [], paidRewards: cards)
            account.open(accountPreview(inputs, kind: .market, price: inputs["entryPrice"].text))
            return CashCase(move: lastMove(account), before: start, after: account.available)
        case "limitPlaced":
            account.place(limitPreview(inputs))
            return CashCase(move: lastMove(account), before: start, after: account.available)
        case "limitFilled":
            account = DemoAccount(available: start + decimal(inputs["margin"]), positions: [], history: [])
            account.place(limitPreview(inputs))
            let before = account.available
            account.process(marks: ["SOL-USD": decimal(inputs["entryPrice"])], rules: rules)
            return CashCase(move: lastMove(account), before: before, after: account.available)
        case "limitCancelled":
            account = DemoAccount(available: start + decimal(inputs["margin"]), positions: [], history: [])
            let order = account.place(limitPreview(inputs))
            let before = account.available
            account.cancel(orderID: order.id)
            return CashCase(move: lastMove(account), before: before, after: account.available)
        case "close":
            var positions = DemoData.positions
            if inputs.has("entryPrice") {
                let margin = decimal(inputs["margin"])
                let leverage = inputs["leverage"].int ?? 1
                positions = [
                    Position(
                        id: inputs["positionId"].text, marketSymbol: "XRP-USD",
                        direction: direction(inputs["direction"]),
                        leverage: leverage, margin: margin, size: margin * Decimal(leverage),
                        entryPrice: decimal(inputs["entryPrice"]))
                ]
            }
            account = DemoAccount(available: start, positions: positions, history: [])
            let mark = inputs.has("exitPrice") ? decimal(inputs["exitPrice"]) : decimal(inputs["markPrice"])
            account.close(
                positionID: inputs["positionId"].text, share: decimal(inputs["share"]), markPrice: mark, rules: rules)
            return CashCase(move: lastMove(account), before: start, after: account.available)
        case "takeProfit", "stopLoss":
            account.process(marks: ["SOL-USD": decimal(inputs["price"])], rules: rules)
            return CashCase(move: lastMove(account), before: start, after: account.available)
        case "liquidated":
            account.process(marks: ["DOGE-USD": .exact("0.2100")], rules: rules)
            return CashCase(move: lastMove(account), before: start, after: account.available)
        case "addMargin":
            account.addMargin(positionID: inputs["positionId"].text, amount: decimal(inputs["amount"]))
            return CashCase(move: lastMove(account), before: start, after: account.available)
        case "funding":
            let move = DemoData.history.first { $0.kind == .funding }?.cashMove
            return CashCase(move: move, before: start, after: start + (move?.amount ?? 0))
        case "send":
            let address = ArbitrumAddress("0x8f3C2b7E41d09A6c5B1e2F7D3a4C9e0B5d6aA91e")
            guard let address else { return nil }
            let quote = SendQuote(amount: decimal(inputs["amount"]), available: start, address: address)
            account.apply(quote)
            let row = account.history.first?.cash
            let move = row.map { CashMove(title: $0.title, amount: -quote.total, note: $0.note ?? "") }
            return CashCase(move: move, before: start, after: account.available)
        case "addFunds":
            account.addFunds(decimal(inputs["amount"]))
            let row = account.history.first
            let move = row?.cash.map { CashMove(title: $0.title, amount: row?.amount ?? 0, note: $0.note ?? "") }
            return CashCase(move: move, before: start, after: account.available)
        case "reward":
            let move = CashMove.reward(decimal(inputs["amount"]))
            return CashCase(move: move, before: start, after: start + move.amount)
        default:
            return nil
        }
    }

    private func limitPreview(_ inputs: JSON) -> OrderPreview {
        let price = inputs.has("entryPrice") ? inputs["entryPrice"].text : "180.00"
        let ticket = OrderTicket(
            market: market("SOL-USD", price: price), direction: .long, kind: .limit(price: .exact(price)),
            leverage: inputs["leverage"].int ?? 5)
        return OrderPreview(ticket: ticket, amount: decimal(inputs["margin"]), rules: rules)
    }

    private func runCashWalk(_ expected: JSON, id: String) {
        var account = DemoAccount(available: decimal(expected["start"]), positions: [], history: [])
        let ticket = OrderTicket(market: market("SOL-USD", price: "187.01"), direction: .long, leverage: 5)
        let position = account.open(OrderPreview(ticket: ticket, amount: 70, rules: rules))
        expectScaled(account.available, expected["afterOpen"], "\(id) afterOpen")
        account.close(positionID: position.id, share: 1, markPrice: .exact("187.01"), rules: rules)
        expectScaled(account.available, expected["afterClose"], "\(id) afterClose")
        expectScaled(account.closed[position.id]?.result, expected["result"], "\(id) result")
    }

    // MARK: History results

    private func runHistoryResult() {
        for item in vectors["historyResult"].array {
            let id = item["id"].text
            visit(id)
            let expected = item["expected"]
            let gross: Decimal
            let openFee: Decimal
            let closeFee: Decimal
            let result: Decimal?
            let returned: Decimal?
            switch item["historyId"].string {
            case "h-xrp"?, "h-trx"?:
                let trade = item["historyId"].string == "h-xrp" ? DemoData.xrpTrade : DemoData.trxTrade
                let legs = TradingMath.cashLegs(trade, feeRate: rules.feeRate)
                (gross, openFee, closeFee) = (legs.gross, legs.openFee, legs.closeFee)
                let entryID = item["historyId"].string == "h-xrp" ? "demo-activity-3" : "demo-activity-4"
                let entry = DemoData.history.first { $0.id == entryID }
                result = entry?.amount
                returned = entry?.cashMove?.amount
            default:
                var account = DemoAccount()
                let estimate = account.close(
                    positionID: "demo-sol-long", share: 1, markPrice: .exact("187.01"), rules: rules)
                gross = estimate?.grossPnL.cents ?? 0
                closeFee = estimate?.feeCents ?? 0
                openFee = TradingMath.fee(notional: 350, rate: rules.feeRate).cents
                result = account.closed["demo-sol-long"]?.result
                returned = account.closed["demo-sol-long"]?.returned
            }
            expectScaled(result, expected["result"], "\(id) result")
            expect(result.map { NumberFormat.signedDollars($0) }, expected["display"].string, "\(id) display")
            expectScaled(gross, expected["gross"], "\(id) gross")
            expectScaled(openFee, expected["openFee"], "\(id) openFee")
            expectScaled(closeFee, expected["closeFee"], "\(id) closeFee")
            expectScaled(returned, expected["returned"], "\(id) returned")
        }
    }

    // MARK: Chart scale and context panel

    private func runTopMovers() {
        for item in vectors["topMovers"].array {
            let id = item["id"].text
            visit(id)
            let markets = item["markets"].array.map { market -> (ticker: String, change: Decimal?) in
                (market["ticker"].text, market["change"].string.map { Decimal.exact($0) })
            }
            let movers = TradeDemo.topMovers(markets, excluding: item["recent"].array.map(\.text))
            expect(movers, item["expected"].array.map(\.text), "\(id) movers")
        }
    }

    private func runChartScale() {
        for item in vectors["chartScale"].array {
            let id = item["id"].text
            visit(id)
            let scale = ChartScale(
                low: decimal(item["dataLow"]), high: decimal(item["dataHigh"]), entry: decimal(item["entry"]),
                liquidation: decimal(item["liquidation"]), mark: decimal(item["mark"]),
                direction: direction(item["direction"]))
            let expected = item["expected"]
            expectScaled(scale.domainLow, expected["domainLow"]["value"], "\(id) domainLow")
            expect(
                NumberFormat.price(scale.domainLow), expected["domainLow"]["display"].text, "\(id) domainLow display")
            expectScaled(scale.domainHigh, expected["domainHigh"]["value"], "\(id) domainHigh")
            expect(
                NumberFormat.price(scale.domainHigh), expected["domainHigh"]["display"].text, "\(id) domainHigh display"
            )
            expect(
                scale.gridlines.map { NumberFormat.price($0) }, expected["gridlines"].array.map(\.text),
                "\(id) gridlines")
            expect(scale.liquidationInside, expected["liquidationInside"].bool ?? false, "\(id) inside")
            expect(scale.edgeLabel, expected["edgeLabel"].string, "\(id) edgeLabel")
        }
    }

    private func runContextPanel() {
        for item in vectors["contextPanel"].array {
            let id = item["id"].text
            visit(id)
            let ids = item["positionIds"].array.map(\.text)
            let marks = item["marks"].object.mapValues { decimal($0) }
            let open = DemoData.positions.filter { ids.contains($0.id) }
            let snapshots = open.compactMap { (position: Position) -> PositionSnapshot? in
                guard let price = marks[position.marketSymbol] ?? DemoData.market(position.marketSymbol)?.price
                else { return nil }
                return position.snapshot(markPrice: price, rules: rules)
            }
            let expected = item["expected"]
            guard let reading = ContextPanelReading(snapshots) else {
                expect(ContextPanelReading.empty, expected["empty"].string ?? "", "\(id) empty")
                expect(expected["positionId"].isNull, true, "\(id) positionId")
                continue
            }
            expect(reading.positionID, expected["positionId"].text, "\(id) positionId")
            expect(reading.title, expected["title"].text, "\(id) title")
            expect(reading.figure, expected["figure"].text, "\(id) figure")
            expect(name(reading.state), expected["state"].text, "\(id) state")
            expect(reading.label, expected["label"].string, "\(id) label")
            let axes = MeterStyle.axes(reading.state)
            expect(axes.width, expected["style"]["wdth"].int ?? -1, "\(id) wdth")
            expect(axes.weight, expected["style"]["wght"].int ?? -1, "\(id) wght")
        }
    }
}
