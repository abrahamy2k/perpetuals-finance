import Foundation

@testable import TradingCore

/// A ticket or auto close issue as the vectors write it: a type and the figure it carries.
struct IssueKey: Equatable, CustomStringConvertible {
    let type: String
    let value: Decimal?

    var description: String {
        value.map { "\(type) \($0)" } ?? type
    }
}

extension VectorRunner {
    func issueKey(_ issue: TicketIssue) -> IssueKey {
        switch issue {
        case .aboveAvailable(let available): IssueKey(type: "aboveAvailable", value: available.rounded(scale: 8))
        case .aboveAvailableWithFee(let available, _):
            IssueKey(type: "aboveAvailableWithFee", value: available.rounded(scale: 8))
        case .belowMinimum(let minimum): IssueKey(type: "belowMinimum", value: minimum.rounded(scale: 8))
        case .leverageOutOfRange(let maximum): IssueKey(type: "leverageOutOfRange", value: Decimal(maximum))
        case .limitPriceMissing: IssueKey(type: "limitPriceMissing", value: nil)
        case .limitWrongSide(let price, _, _): IssueKey(type: "limitWrongSide", value: price.rounded(scale: 8))
        case .takeProfitWrongSide(let price): IssueKey(type: "takeProfitWrongSide", value: price.rounded(scale: 8))
        case .stopLossWrongSide(let price): IssueKey(type: "stopLossWrongSide", value: price.rounded(scale: 8))
        case .stopLossBeyondLiquidation(let price):
            IssueKey(type: "stopLossBeyondLiquidation", value: price.rounded(scale: 8))
        }
    }

    func expectedIssues(_ json: JSON) -> [IssueKey] {
        json.array.map { IssueKey(type: $0["type"].text, value: optionalDecimal($0["value"])?.rounded(scale: 8)) }
    }

    func ticket(_ item: JSON, maxLeverage: Int) -> OrderTicket {
        OrderTicket(
            market: market(item["market"].text, price: item["marketPrice"].text, maxLeverage: maxLeverage),
            direction: direction(item["direction"]),
            kind: orderKind(item["kind"]),
            amount: optionalDecimal(item["amount"]),
            amountMode: item["amountMode"].string == "size" ? .size : .margin,
            leverage: item["leverage"].int ?? 0,
            autoClose: autoClose(item["autoClose"])
        )
    }

    func runTicket() {
        for item in vectors["ticket"]["validation"].array {
            runValidation(item)
        }
        for item in vectors["ticket"]["previews"].array {
            runPreview(item)
        }
        for item in vectors["ticket"]["limitStart"].array {
            let id = item["id"].text
            visit(id)
            for side in [Direction.long, .short] {
                let start = LimitPrice.starting(direction: side, market: decimal(item["currentPrice"]))
                let expected = item["expected"][side.rawValue]
                expectScaled(start, expected["value"], "\(id) \(side.rawValue)")
                expect(NumberFormat.price(start), expected["display"].text, "\(id) \(side.rawValue)")
            }
        }
        for item in vectors["ticket"]["rememberedLeverage"].array {
            visit(item["id"].text)
            let remembered = OrderTicket.rememberedLeverage(last: item["lastLeverage"].int, rules: rules)
            expect(remembered, item["expected"].int, item["id"].text)
        }
    }

    private func runValidation(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let result = TicketValidator.evaluate(
            ticket(item, maxLeverage: item["maxLeverage"].int ?? 80),
            available: decimal(item["available"]),
            rules: rules
        )
        let expected = item["expected"]
        let type: String
        switch result {
        case .empty: type = "empty"
        case .valid: type = "valid"
        case .invalid: type = "invalid"
        }
        expect(type, expected["state"].text, id)
        expect(result.issues.map(issueKey), expectedIssues(expected["issues"]), id)
        for (issue, raw) in zip(result.issues, expected["issues"].array) {
            if raw.has("needed") {
                var needed: Decimal?
                if case .aboveAvailableWithFee(_, let value) = issue { needed = value }
                expectScaled(needed, raw["needed"], "\(id) needed")
            }
            if raw.has("message") { expect(TicketCopy.message(for: issue), raw["message"].text, "\(id) message") }
        }
        if expected.has("margin"), expected.has("size") {
            expectScaled(result.preview?.margin, expected["margin"], "\(id) margin")
            expectScaled(result.preview?.size, expected["size"], "\(id) size")
        }
    }

    private func runPreview(_ item: JSON) {
        let id = item["id"].text
        visit(id)
        let preview = OrderPreview(ticket: ticket(item, maxLeverage: 80), amount: decimal(item["amount"]), rules: rules)
        let expected = item["expected"]
        let asset = String(item["market"].text.split(separator: "-").first ?? "")
        let present: [(String, Decimal?)] = [
            ("takeProfitResult", preview.takeProfitResult),
            ("stopLossResult", preview.stopLossResult),
        ]
        for (key, value) in present where !expected.has(key) {
            expect(value == nil, true, "\(id) \(key) should be absent")
        }
        let figures = [
            Figure(key: "margin", value: preview.margin, shown: NumberFormat.dollars(preview.margin)),
            Figure(key: "size", value: preview.size, shown: NumberFormat.dollars(preview.size)),
            Figure(
                key: "quantity", value: preview.quantity, shown: NumberFormat.quantity(preview.quantity, asset: asset)
            ),
            Figure(key: "entryPrice", value: preview.entryPrice, shown: NumberFormat.price(preview.entryPrice)),
            Figure(
                key: "liquidationPrice",
                value: preview.liquidationPrice,
                shown: NumberFormat.liquidationPrice(preview.liquidationPrice, direction: preview.direction)
            ),
            Figure(
                key: "distanceToLiquidation",
                value: preview.distanceToLiquidation,
                shown: NumberFormat.riskPercent(preview.distanceToLiquidation)
            ),
            Figure(key: "fee", value: preview.fee, shown: NumberFormat.dollars(preview.fee)),
            Figure(
                key: "takeProfitResult",
                value: preview.takeProfitResult,
                shown: preview.takeProfitResult.map { NumberFormat.signedDollars($0) }
            ),
            Figure(
                key: "stopLossResult",
                value: preview.stopLossResult,
                shown: preview.stopLossResult.map { NumberFormat.signedDollars($0) }
            ),
        ]
        expectFigures(figures.filter { expected.has($0.key) }, expected, id)
        expect(assessment(preview.assessment), expectedAssessment(expected), id)
        expect(preview.highLeverageNotice, expected["highLeverageNotice"].bool ?? false, id)
        let marker = NumberFormat.meterMarker(MeterPosition(gap: preview.distanceToLiquidation).fraction)
        expect(marker, expected["meter"]["display"].text, id)
    }
}
