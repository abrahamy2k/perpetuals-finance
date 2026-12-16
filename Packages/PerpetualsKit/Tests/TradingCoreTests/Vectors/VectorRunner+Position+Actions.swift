import Foundation

@testable import TradingCore

extension VectorRunner {
    func runClose() {
        for item in vectors["close"]["estimates"].array {
            let id = item["id"].text
            visit(id)
            guard let position = definedPosition(item["positionId"].text) else {
                expect(item["positionId"].text, "a defined position", id)
                continue
            }
            let snapshot = position.snapshot(markPrice: decimal(item["markPrice"]), rules: rules)
            let estimate = snapshot.closeEstimate(share: decimal(item["share"]), rules: rules)
            let expected = item["expected"]
            let figures = [
                Figure(key: "grossPnL", value: estimate.grossPnL, shown: NumberFormat.signedDollars(estimate.grossPnL)),
                Figure(key: "fee", value: estimate.fee, shown: NumberFormat.dollars(estimate.fee)),
                Figure(key: "netPnL", value: estimate.netPnL, shown: NumberFormat.signedDollars(estimate.netPnL)),
                Figure(
                    key: "returnedToAvailable",
                    value: estimate.returnedToAvailable,
                    shown: NumberFormat.dollars(estimate.returnedToAvailable)
                ),
                Figure(
                    key: "liquidationPrice",
                    value: estimate.liquidationPrice,
                    shown: NumberFormat.liquidationPrice(estimate.liquidationPrice, direction: position.direction)
                ),
            ]
            expectFigures(figures, expected, id)
            expectScaled(estimate.remaining.margin, expected["remaining"]["margin"], "\(id) margin")
            expectScaled(estimate.remaining.size, expected["remaining"]["size"], "\(id) size")
            expectScaled(estimate.remaining.quantity, expected["remaining"]["quantity"], "\(id) quantity")
        }
        for item in vectors["close"]["chips"].array {
            let id = item["id"].text
            visit(id)
            for (share, allowed) in item["expected"].object {
                let canClose = CloseEstimate.canClose(
                    margin: decimal(item["margin"]), share: .exact(share), rules: rules
                )
                expect(canClose, allowed.bool ?? false, "\(id) \(share)")
            }
        }
    }

    func runAddMargin() {
        for item in vectors["addMargin"].array {
            let id = item["id"].text
            visit(id)
            guard let position = definedPosition(item["positionId"].text) else {
                expect(item["positionId"].text, "a defined position", id)
                continue
            }
            let state = AddMarginState.evaluate(
                position,
                amount: decimal(item["amount"]),
                available: decimal(item["available"]),
                markPrice: decimal(item["markPrice"]),
                rules: rules
            )
            checkAddMargin(state, item["expected"], id)
        }
    }

    private func checkAddMargin(_ state: AddMarginState, _ expected: JSON, _ id: String) {
        let type: String
        switch state {
        case .empty: type = "empty"
        case .valid: type = "valid"
        case .invalid: type = "invalid"
        }
        expect(type, expected["state"].text, id)
        guard let result = state.result, expected.has("margin") else { return }
        let issues = state.issues.map { issue -> IssueKey in
            switch issue {
            case .aboveAvailable(let available): IssueKey(type: "aboveAvailable", value: available.rounded(scale: 8))
            case .aboveSize(let maximum): IssueKey(type: "aboveSize", value: maximum.rounded(scale: 8))
            }
        }
        expect(issues, expectedIssues(expected["issues"]), id)
        expect(result.position.margin, decimal(expected["margin"]), id)
        guard expected.has("before"), expected.has("after") else { return }
        checkReading(result.before, expected["before"], "\(id) before")
        checkReading(result.after, expected["after"], "\(id) after")
        let leverage = result.after.effectiveLeverage
        expectScaled(leverage, expected["after"]["effectiveLeverage"]["value"], "\(id) effective leverage")
        expect(NumberFormat.effectiveLeverage(leverage), expected["after"]["effectiveLeverage"]["display"].text, id)
    }

    private func checkReading(_ snapshot: PositionSnapshot, _ side: JSON, _ label: String) {
        let risk = snapshot.risk
        let figures = [
            Figure(
                key: "liquidationPrice",
                value: snapshot.liquidationPrice,
                shown: NumberFormat.liquidationPrice(snapshot.liquidationPrice, direction: snapshot.position.direction)
            ),
            Figure(
                key: "distanceToLiquidation",
                value: risk.distanceToLiquidation,
                shown: NumberFormat.riskPercent(risk.distanceToLiquidation)
            ),
            Figure(key: "bufferLeft", value: risk.bufferLeft, shown: NumberFormat.bufferPercent(risk.bufferLeft)),
        ]
        expectFigures(figures, side, label)
        expect(name(snapshot.assessment.state), side["state"].text, label)
    }

    func runAutoClose() {
        for item in vectors["autoClose"].array {
            let id = item["id"].text
            visit(id)
            guard let position = definedPosition(item["positionId"].text) else {
                expect(item["positionId"].text, "a defined position", id)
                continue
            }
            let snapshot = position.snapshot(markPrice: decimal(item["markPrice"]), rules: rules)
            let result = TicketValidator.checkPositionAutoClose(snapshot, autoClose: autoClose(item["autoClose"]))
            let expected = item["expected"]
            expect(result.issues.map(issueKey), expectedIssues(expected["issues"]), id)
            let notices = result.notices.map { notice -> [String] in
                switch notice {
                case .stopLossKeepsProfit(let amount):
                    ["stopLossKeepsProfit", "\(amount.rounded(scale: 8))", NumberFormat.signedDollars(amount)]
                case .takeProfitAtLoss(let amount):
                    ["takeProfitAtLoss", "\(amount.rounded(scale: 8))", NumberFormat.signedDollars(amount)]
                }
            }
            let wanted = expected["notices"].array.map {
                [$0["type"].text, "\(decimal($0["value"]).rounded(scale: 8))", $0["display"].text]
            }
            expect(notices, wanted, id)
        }
    }
}
