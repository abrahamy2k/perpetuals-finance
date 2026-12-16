import Foundation

@testable import TradingCore

extension VectorRunner {
    func runFormat() {
        let format = vectors["format"]
        let plain: [(String, (Decimal) -> String)] = [
            ("dollars", { NumberFormat.dollars($0) }),
            ("signedDollars", { NumberFormat.signedDollars($0) }),
            ("price", { NumberFormat.price($0) }),
            ("riskPercent", { NumberFormat.riskPercent($0) }),
            ("bufferPercent", { NumberFormat.bufferPercent($0) }),
            ("signedPercent", { NumberFormat.signedPercent($0) }),
            ("percent", { NumberFormat.percent($0) }),
            ("fundingPercent", { NumberFormat.fundingPercent($0) }),
            ("compactDollars", { NumberFormat.compactDollars($0) }),
            ("effectiveLeverage", { NumberFormat.effectiveLeverage($0) }),
        ]
        for (key, formatter) in plain {
            for item in format[key].array {
                visit(item["id"].text)
                expect(formatter(decimal(item["input"])), item["expected"].text, item["id"].text)
            }
        }
        for item in format["liquidationPrice"].array {
            visit(item["id"].text)
            let text = NumberFormat.liquidationPrice(decimal(item["input"]), direction: direction(item["direction"]))
            expect(text, item["expected"].text, item["id"].text)
        }
        runWholeNumbersAndScales(format)
        runSeparators(format["separators"].array)
        runMeterMarkers(format["meterMarker"].array)
    }

    private func runWholeNumbersAndScales(_ format: JSON) {
        for item in format["leverage"].array {
            visit(item["id"].text)
            expect(NumberFormat.leverage(item["input"].int ?? 0), item["expected"].text, item["id"].text)
        }
        for item in format["quantity"].array {
            visit(item["id"].text)
            let text = NumberFormat.quantity(decimal(item["input"]), asset: item["asset"].text)
            expect(text, item["expected"].text, item["id"].text)
        }
        for item in format["priceScale"].array {
            visit(item["id"].text)
            expect(NumberFormat.priceScale(for: decimal(item["input"])), item["expected"].int, item["id"].text)
        }
    }

    private func runSeparators(_ cases: [JSON]) {
        let formatters: [String: (Decimal, [JSON], Separators) -> String] = [
            "dollars": { value, _, marks in NumberFormat.dollars(value, separators: marks) },
            "signedDollars": { value, _, marks in NumberFormat.signedDollars(value, separators: marks) },
            "price": { value, _, marks in NumberFormat.price(value, separators: marks) },
            "liquidationPrice": { value, extra, marks in
                NumberFormat.liquidationPrice(
                    value, direction: self.direction(extra.first ?? .null), separators: marks
                )
            },
            "riskPercent": { value, _, marks in NumberFormat.riskPercent(value, separators: marks) },
            "signedPercent": { value, _, marks in NumberFormat.signedPercent(value, separators: marks) },
            "compactDollars": { value, _, marks in NumberFormat.compactDollars(value, separators: marks) },
            "quantity": { value, extra, marks in
                NumberFormat.quantity(value, asset: extra.first?.text ?? "", separators: marks)
            },
            "effectiveLeverage": { value, _, marks in NumberFormat.effectiveLeverage(value, separators: marks) },
            "fundingPercent": { value, _, marks in NumberFormat.fundingPercent(value, separators: marks) },
        ]
        for item in cases {
            let id = item["id"].text
            visit(id)
            guard let formatter = formatters[item["formatter"].text] else {
                expect(item["formatter"].text, "a known formatter", id)
                continue
            }
            let value = decimal(item["input"])
            let extra = item["extra"].array
            expect(formatter(value, extra, separators(item["separators"].text)), item["expected"].text, id)
            expect(formatter(value, extra, .us), item["expectedUS"].text, id)
        }
    }

    private func runMeterMarkers(_ cases: [JSON]) {
        for item in cases {
            visit(item["id"].text)
            let meter = MeterPosition(gap: decimal(item["input"]))
            expect(NumberFormat.meterMarker(meter.fraction), item["expected"].text, item["id"].text)
            expect(meter.isPinned, item["pinned"].bool ?? false, item["id"].text)
        }
    }
}
