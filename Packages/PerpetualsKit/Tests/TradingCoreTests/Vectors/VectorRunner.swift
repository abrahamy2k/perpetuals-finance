import Foundation
import XCTest

@testable import TradingCore

/// One figure of a case: the exact value and the text shown for it.
struct Figure {
    let key: String
    let value: Decimal?
    let shown: String?
}

/// Runs the cases of the shared test vectors against the core.
///
/// The same runner serves two purposes: with `asserting` on it reports every mismatch;
/// with it off it only records which case ids it ran, for the coverage check.
final class VectorRunner {
    let vectors: JSON
    let asserting: Bool
    let rules: TradingRules
    let riskRule = RiskRule.standard
    private(set) var visited: Set<String> = []
    /// Case ids that reached at least one comparison: the first word of each label.
    private(set) var compared: Set<String> = []

    init(asserting: Bool) throws {
        guard let url = Bundle.module.url(forResource: "test-vectors", withExtension: "json") else {
            throw VectorError.missingFile
        }
        vectors = try JSONDecoder().decode(JSON.self, from: Data(contentsOf: url))
        self.asserting = asserting
        let raw = vectors["rules"]
        rules = TradingRules(
            maintenanceMarginRate: .exact(raw["maintenanceMarginRate"].text),
            feeRate: .exact(raw["feeRate"].text),
            minimumMargin: .exact(raw["minimumMargin"].text)
        )
    }

    enum VectorError: Error {
        case missingFile
    }

    // MARK: Recording and comparing

    func visit(_ id: String) {
        visited.insert(id)
    }

    func expect<T: Equatable>(
        _ actual: T,
        _ expected: T,
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        record(label)
        guard asserting else { return }
        XCTAssertEqual(actual, expected, label, file: file, line: line)
    }

    private func record(_ label: String) {
        compared.insert(String(label.prefix { $0 != " " }))
    }

    /// Compares an exact result with the vector's value after rounding both to `scale`.
    func expectScaled(
        _ actual: Decimal?,
        _ expected: JSON,
        scale: Int = 8,
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        record(label)
        guard asserting else { return }
        guard let actual else {
            return XCTFail("\(label): no value", file: file, line: line)
        }
        let want = decimal(expected).rounded(scale: scale)
        XCTAssertEqual(actual.rounded(scale: scale), want, "\(label): expected \(want)", file: file, line: line)
    }

    // MARK: Reading values

    /// Checks figures that carry a `value` and a `display` in the expected object.
    func expectFigures(_ figures: [Figure], _ expected: JSON, _ id: String) {
        for figure in figures {
            expectScaled(figure.value, expected[figure.key]["value"], "\(id) \(figure.key)")
            expect(figure.shown, expected[figure.key]["display"].string, "\(id) \(figure.key)")
        }
    }

    func decimal(_ json: JSON) -> Decimal {
        if let text = json.string { return .exact(text) }
        if let value = json.int { return Decimal(value) }
        return 0
    }

    func optionalDecimal(_ json: JSON) -> Decimal? {
        json.isNull ? nil : decimal(json)
    }

    func direction(_ json: JSON) -> Direction {
        json.string == "short" ? .short : .long
    }

    func state(_ json: JSON) -> RiskState? {
        switch json.string {
        case "safe": .safe
        case "caution": .caution
        case "danger": .danger
        default: nil
        }
    }

    func separators(_ name: String) -> Separators {
        let raw = vectors["separators"][name]
        return Separators(decimal: raw["decimal"].text, grouping: raw["grouping"].text)
    }

    func autoClose(_ json: JSON) -> AutoClose {
        AutoClose(takeProfit: optionalDecimal(json["takeProfit"]), stopLoss: optionalDecimal(json["stopLoss"]))
    }

    func orderKind(_ json: JSON) -> OrderKind {
        json["type"].string == "limit" ? .limit(price: decimal(json["price"])) : .market
    }

    func market(_ symbol: String, price: String, maxLeverage: Int = 80) -> Market {
        let base = String(symbol.split(separator: "-").first ?? Substring(symbol))
        return Market(
            symbol: symbol, baseAsset: base, name: base, price: .exact(price), change24h: 0, maxLeverage: maxLeverage
        )
    }

    func definedPosition(_ id: String, margin: Decimal? = nil) -> Position? {
        guard let raw = vectors["positionDefinitions"].array.first(where: { $0["id"].string == id }) else {
            return nil
        }
        return Position(
            id: id,
            marketSymbol: raw["marketSymbol"].text,
            direction: direction(raw["direction"]),
            leverage: raw["leverage"].int ?? 1,
            margin: margin ?? decimal(raw["margin"]),
            size: decimal(raw["size"]),
            entryPrice: decimal(raw["entryPrice"]),
            autoClose: autoClose(raw["autoClose"])
        )
    }

    /// The assessment in the shape the vectors use.
    func assessment(_ assessment: RiskAssessment) -> [String: String] {
        [
            "state": name(assessment.state),
            "reason": assessment.reason?.rawValue ?? "null",
            "byBuffer": name(assessment.byBuffer),
            "byDistance": name(assessment.byDistance),
        ]
    }

    func expectedAssessment(_ json: JSON) -> [String: String] {
        [
            "state": json["state"].text,
            "reason": json["reason"].string ?? "null",
            "byBuffer": json["byBuffer"].text,
            "byDistance": json["byDistance"].text,
        ]
    }

    func name(_ state: RiskState) -> String {
        switch state {
        case .safe: "safe"
        case .caution: "caution"
        case .danger: "danger"
        }
    }

    /// Every section of the file.
    func runAll() {
        runFormat()
        runMath()
        runRisk()
        runPositions()
        runAccount()
        runDemoAccount()
        runRewards()
        runLimitFee()
        runLimitStart()
        runAutoCloseDrag()
        runTicket()
        runClose()
        runAddMargin()
        runAddMarginChips()
        runReserve()
        runCopy()
        runAddMarginPreviewAndActivity()
        runPendingAndAway()
        runLedgerAndChart()
        runAutoClose()
        runPriceMoved()
        runOrderFlow()
        runAmountInput()
        runFeed()
        runLive()
        runLiveSeed()
        runVenueStates()
    }
}
