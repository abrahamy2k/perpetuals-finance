import XCTest

@testable import TradingCore

final class SendFlowTests: XCTestCase {
    private let available = DemoData.account.available
    private let demoAddress = "0x8f3C2b7E41d09A6c5B1e2F7D3a4C9e0B5d6aA91e"

    func testMaximumLeavesTheNetworkFee() {
        XCTAssertEqual(NumberFormat.dollars(SendRules.maximum(available: available)), "$1,949.14")
        XCTAssertEqual(SendRules.maximum(available: Decimal.exact("0.50")), 0)
    }

    func testAmountStates() {
        XCTAssertEqual(SendAmountState.evaluate(nil, available: available), .empty)
        XCTAssertEqual(SendAmountState.evaluate(0, available: available), .empty)
        XCTAssertEqual(SendAmountState.evaluate(250, available: available), .valid)
        XCTAssertEqual(SendAmountState.evaluate(Decimal.exact("1949.14"), available: available), .valid)
        XCTAssertEqual(SendAmountState.evaluate(Decimal.exact("1949.15"), available: available), .aboveAvailable)
        XCTAssertEqual(SendAmountState.evaluate(2500, available: available), .aboveAvailable)
        XCTAssertEqual(SendAmountState.evaluate(Decimal.exact("4.99"), available: available), .belowMinimum)
        XCTAssertEqual(SendAmountState.evaluate(5, available: available), .valid)
    }

    func testAmountMessages() {
        XCTAssertEqual(
            SendAmountState.aboveAvailable.message(available: available),
            "You can send up to $1,949.14, plus a $1.00 network fee."
        )
        XCTAssertEqual(SendAmountState.belowMinimum.message(available: available), "The smallest send is $5.00.")
        XCTAssertNil(SendAmountState.valid.message(available: available))
        // With nothing to send it says so before anything is typed.
        for nothing in ["0", "0.80", "1"] {
            XCTAssertEqual(SendAmountState.empty.message(available: .exact(nothing)), "Nothing available to send.")
        }
        XCTAssertNil(SendAmountState.empty.message(available: .exact("1.01")))
    }

    func testAddress() throws {
        let address = try XCTUnwrap(ArbitrumAddress(" \(demoAddress)\n"))
        XCTAssertEqual(address.text, demoAddress)
        XCTAssertEqual(address.short, "0x8f3C\u{2026}A91e")
        XCTAssertNil(ArbitrumAddress("0x8f3C2b7E41d0"))
        XCTAssertNil(ArbitrumAddress("0x8f3C2b7E41d09A6c5B1e2F7D3a4C9e0B5d6aA91g"))
        XCTAssertNil(ArbitrumAddress("8f3C2b7E41d09A6c5B1e2F7D3a4C9e0B5d6aA91e00"))
        XCTAssertEqual(AddressFieldState.evaluate("  "), .empty)
        XCTAssertEqual(AddressFieldState.evaluate("0x8f3C2b7E41d0"), .invalid)
        // Nobody holds the zero address.
        XCTAssertEqual(AddressFieldState.evaluate("0x" + String(repeating: "0", count: 40)), .invalid)
        XCTAssertEqual(AddressFieldState.evaluate(demoAddress).address, address)
    }

    func testQuoteMatchesTheDemoSend() throws {
        let quote = SendQuote(amount: 250, available: available, address: try XCTUnwrap(ArbitrumAddress(demoAddress)))
        XCTAssertEqual(NumberFormat.dollars(quote.total), "$251.00")
        XCTAssertEqual(NumberFormat.dollars(quote.availableAfter), "$1,699.14")
        XCTAssertEqual(quote.sendTitle, "Send $250")
        XCTAssertEqual(quote.activity.amount, -251)
        XCTAssertEqual(quote.activity.kind, .sent(to: demoAddress))
        let cents = SendQuote(amount: Decimal.exact("12.50"), available: available, address: quote.address)
        XCTAssertEqual(cents.sendTitle, "Send $12.50")
    }

    func testOutcomesFollowTheTruthRules() {
        XCTAssertEqual(SendOutcome.sent.title(amount: 250), "$250.00 sent")
        XCTAssertTrue(SendOutcome.sent.movesFunds)
        XCTAssertEqual(SendOutcome.allCases.filter(\.movesFunds), [.sent])
        XCTAssertEqual(SendOutcome.allCases.filter(\.canRetry), [.notSent, .rejected])
        for outcome in SendOutcome.allCases {
            let charged = outcome.body?.contains("Nothing was charged") ?? false
            XCTAssertEqual(charged, outcome == .notSent || outcome == .rejected, outcome.rawValue)
        }
    }
}
