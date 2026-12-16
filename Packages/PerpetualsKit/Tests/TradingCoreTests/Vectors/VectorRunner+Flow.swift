import Foundation

@testable import TradingCore

extension VectorRunner {
    func runPriceMoved() {
        let threshold = decimal(vectors["rules"]["priceMovedThreshold"])
        for item in vectors["priceMoved"].array {
            let id = item["id"].text
            visit(id)
            let expected = item["expected"]
            let move = TradingMath.priceMove(from: decimal(item["reviewedPrice"]), to: decimal(item["currentPrice"]))
            expectScaled(move, expected["move"]["value"], "\(id) move")
            expect(NumberFormat.percent(move), expected["move"]["display"].text, id)
            expect(move >= threshold, expected["moved"].bool ?? false, id)
            for (side, key) in [(Direction.long, "liquidationLong"), (.short, "liquidationShort")] {
                let ticket = OrderTicket(
                    market: market("SOL-USD", price: item["currentPrice"].text),
                    direction: side,
                    leverage: item["leverage"].int ?? 0
                )
                let preview = OrderPreview(ticket: ticket, amount: decimal(item["margin"]), rules: rules)
                let shown = NumberFormat.liquidationPrice(preview.liquidationPrice, direction: side)
                expect(shown, expected[key].text, "\(id) \(key)")
            }
        }
    }

    func flowPreview(kind: OrderKind, price: String) -> OrderPreview {
        let ticket = OrderTicket(
            market: market("SOL-USD", price: price, maxLeverage: 25), direction: .long, kind: kind, leverage: 5
        )
        return OrderPreview(ticket: ticket, amount: 70, rules: rules)
    }

    func runOrderFlow() {
        let flow = OrderFlow(
            priceMovedThreshold: decimal(vectors["rules"]["priceMovedThreshold"]),
            slippageTolerance: decimal(vectors["rules"]["slippageTolerance"])
        )
        let simple: [String: OrderFlowEvent] = [
            "acceptNewPrice": .acceptNewPrice, "confirm": .confirm, "filled": .filled, "rejected": .rejected,
            "notSent": .notSent, "timedOut": .timedOut, "found": .found, "absent": .absent,
            "lookupExpired": .lookupExpired, "retry": .retry, "edit": .edit,
        ]
        for item in vectors["orderFlow"].array {
            let id = item["id"].text
            visit(id)
            let kind: OrderKind = item["kind"].string == "limit" ? .limit(price: .exact("180.00")) : .market
            var state = OrderFlowState.editing
            for raw in item["events"].array.map(\.text) {
                let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
                let name = parts.first ?? ""
                let event: OrderFlowEvent
                switch name {
                case "review": event = .review(flowPreview(kind: kind, price: "187.01"))
                case "priceUpdated": event = .priceUpdated(flowPreview(kind: kind, price: parts.last ?? "187.01"))
                default:
                    guard let known = simple[name] else {
                        expect(name, "a known event", id)
                        continue
                    }
                    event = known
                }
                state = flow.reduce(state, event)
            }
            expect(label(state), item["expected"].text, id)
            expect(state.nothingCharged, item["nothingCharged"].bool ?? false, id)
            if item.has("expectedEntryPrice") {
                guard case .reviewing(let preview) = state else {
                    expect(label(state), "reviewing", id)
                    continue
                }
                expect(preview.entryPrice, decimal(item["expectedEntryPrice"]), id)
            }
        }
    }

    func label(_ state: OrderFlowState) -> String {
        switch state {
        case .editing: "editing"
        case .reviewing: "reviewing"
        case .priceMoved: "priceMoved"
        case .submitting: "submitting"
        case .completed(let outcome): "completed." + label(outcome)
        case .rejected: "rejected"
        case .notSent: "notSent"
        case .unknown: "unknown"
        case .stillChecking: "stillChecking"
        }
    }

    func label(_ outcome: OrderOutcome) -> String {
        switch outcome {
        case .positionOpened: "positionOpened"
        case .limitOrderPlaced: "limitOrderPlaced"
        case .openedAfterDelay: "openedAfterDelay"
        }
    }

    func runAmountInput() {
        let input = vectors["amountInput"]
        let limits = input["limits"]
        let empty = AmountInput(
            maxIntegerDigits: limits["maxIntegerDigits"].int ?? 7,
            maxFractionDigits: limits["maxFractionDigits"].int ?? 2
        )
        for item in input["keys"].array {
            let id = item["id"].text
            visit(id)
            var typed = empty
            for key in item["keys"].array.map(\.text) {
                switch key {
                case ".": typed.press(.decimalSeparator)
                case "delete": typed.press(.delete)
                default: typed.press(.digit(Int(key) ?? -1))
                }
            }
            expect(typed.text, item["expectedText"].text, id)
            expect(typed.display(), item["expectedDisplay"].text, id)
            expect(typed.display(separators: separators("commaDecimal")), item["expectedDisplayCommaDecimal"].text, id)
        }
        for item in input["paste"].array {
            let id = item["id"].text
            visit(id)
            var pasted = empty
            let accepted = pasted.paste(item["input"].text, separators: separators(item["separators"].text))
            expect(accepted, !item["expectedText"].isNull, id)
            expect(pasted.text, item["expectedText"].string ?? "", id)
        }
    }

    func runFeed() {
        let splitMix = vectors["feed"]["splitMix64"]
        visit(splitMix["id"].text)
        var generator = SeededGenerator(seed: UInt64(splitMix["seed"].text) ?? 0)
        let values = splitMix["first"].array.map { _ in String(generator.next()) }
        expect(values, splitMix["first"].array.map(\.text), splitMix["id"].text)

        // Every price walk in the file, including the one whose prices cross a magnitude band.
        let walks = vectors["feed"].object.filter { $0.value.has("steps") }
        for key in walks.keys.sorted() {
            runPriceWalk(walks[key] ?? .null)
        }
    }

    private func runPriceWalk(_ walk: JSON) {
        let id = walk["id"].text
        visit(id)
        let markets = walk["markets"].array.map { market($0["symbol"].text, price: $0["price"].text) }
        var demo = DemoPriceWalk(
            markets: markets,
            seed: UInt64(walk["seed"].text) ?? 0,
            maxStepBasisPoints: walk["maxStepBasisPoints"].int ?? 15
        )
        for (index, step) in walk["steps"].array.enumerated() {
            let ticks = demo.next()
            let wanted = step.array.map { "\($0["symbol"].text) \(decimal($0["price"])) \($0["sequence"].int ?? 0)" }
            expect(ticks.map { "\($0.symbol) \($0.price) \($0.sequence)" }, wanted, "\(id) step \(index + 1)")
        }
    }
}
