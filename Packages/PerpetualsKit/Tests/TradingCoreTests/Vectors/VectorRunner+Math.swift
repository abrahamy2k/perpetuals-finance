import Foundation

@testable import TradingCore

extension VectorRunner {
    func runMath() {
        let formulas = priceFormulas().merging(moneyFormulas()) { first, _ in first }
        for (key, cases) in vectors["math"].object {
            for item in cases.array {
                let id = item["id"].text
                visit(id)
                guard let formula = formulas[key] else {
                    expect(key, "a known formula", id)
                    continue
                }
                expectScaled(formula(item), item["expected"], scale: item["scale"].int ?? 8, id)
            }
        }
    }

    private func priceFormulas() -> [String: (JSON) -> Decimal] {
        [
            "size": { TradingMath.size(margin: self.decimal($0["margin"]), leverage: $0["leverage"].int ?? 0) },
            "marginFromSize": {
                TradingMath.marginForSize(self.decimal($0["size"]), leverage: $0["leverage"].int ?? 0)
            },
            "quantity": { TradingMath.quantity(size: self.decimal($0["size"]), price: self.decimal($0["price"])) },
            "liquidationPrice": { self.liquidation($0) },
            "distanceToLiquidation": {
                TradingMath.distanceToLiquidation(
                    direction: self.direction($0["direction"]),
                    markPrice: self.decimal($0["markPrice"]),
                    liquidationPrice: self.decimal($0["liquidationPrice"])
                )
            },
            "bufferLeft": { self.buffer($0) },
            "priceForReturnOnMargin": { self.priceForReturn($0) },
            "returnOnMarginAtPrice": { self.returnAtPrice($0) },
            "priceMove": {
                TradingMath.priceMove(from: self.decimal($0["reviewedPrice"]), to: self.decimal($0["currentPrice"]))
            },
            "slippageLimit": {
                TradingMath.slippageLimit(
                    direction: self.direction($0["direction"]),
                    acceptedPrice: self.decimal($0["acceptedPrice"]),
                    tolerance: self.decimal($0["tolerance"])
                )
            },
        ]
    }

    private func moneyFormulas() -> [String: (JSON) -> Decimal] {
        let mmr = rules.maintenanceMarginRate
        return [
            "unrealisedPnL": {
                TradingMath.unrealisedPnL(
                    direction: self.direction($0["direction"]),
                    quantity: self.decimal($0["quantity"]),
                    entryPrice: self.decimal($0["entryPrice"]),
                    markPrice: self.decimal($0["markPrice"])
                )
            },
            "returnOnMargin": {
                TradingMath.returnOnMargin(pnl: self.decimal($0["pnl"]), margin: self.decimal($0["margin"]))
            },
            "largestLoss": {
                TradingMath.largestLoss(
                    margin: self.decimal($0["margin"]), size: self.decimal($0["size"]), maintenanceMarginRate: mmr
                )
            },
            "fee": { TradingMath.fee(notional: self.decimal($0["notional"]), rate: self.decimal($0["rate"])) },
            "fundingPerHour": {
                TradingMath.fundingPerHour(
                    direction: self.direction($0["direction"]),
                    size: self.decimal($0["size"]),
                    ratePerHour: self.decimal($0["ratePerHour"])
                )
            },
            "realisedPnL": { self.realised($0) },
            "effectiveLeverage": {
                TradingMath.effectiveLeverage(size: self.decimal($0["size"]), margin: self.decimal($0["margin"]))
            },
        ]
    }

    private func liquidation(_ item: JSON) -> Decimal {
        TradingMath.liquidationPrice(
            direction: direction(item["direction"]),
            entryPrice: decimal(item["entryPrice"]),
            margin: decimal(item["margin"]),
            size: decimal(item["size"]),
            maintenanceMarginRate: decimal(item["maintenanceMarginRate"])
        )
    }

    private func buffer(_ item: JSON) -> Decimal {
        TradingMath.bufferLeft(
            direction: direction(item["direction"]),
            entryPrice: decimal(item["entryPrice"]),
            markPrice: decimal(item["markPrice"]),
            liquidationPrice: decimal(item["liquidationPrice"])
        )
    }

    private func priceForReturn(_ item: JSON) -> Decimal {
        TradingMath.price(
            forReturnOnMargin: decimal(item["target"]),
            direction: direction(item["direction"]),
            entryPrice: decimal(item["entryPrice"]),
            leverage: item["leverage"].int ?? 0
        )
    }

    private func returnAtPrice(_ item: JSON) -> Decimal {
        TradingMath.returnOnMargin(
            atPrice: decimal(item["price"]),
            direction: direction(item["direction"]),
            entryPrice: decimal(item["entryPrice"]),
            leverage: item["leverage"].int ?? 0
        )
    }

    private func realised(_ item: JSON) -> Decimal {
        let trade = ClosedTrade(
            direction: direction(item["direction"]),
            margin: decimal(item["margin"]),
            leverage: item["leverage"].int ?? 0,
            entryPrice: decimal(item["entryPrice"]),
            exitPrice: decimal(item["exitPrice"])
        )
        return TradingMath.realisedPnL(trade, feeRate: decimal(item["feeRate"]))
    }
}
