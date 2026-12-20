import Foundation
import TradingCore

/// What the app opens to, read from launch arguments so previews, UI tests and the case's scenarios
/// can open a fixed state. With no arguments Home opens on the standard account and prices move.
struct LaunchConfiguration: Equatable {
    /// Scripted Home state. Set means prices hold still, so the state stays exactly as designed.
    var scenario: HomeOverview.Scenario?
    /// Forces the Increase Contrast treatment on top of the system setting.
    var increaseContrast = false
    /// Forces the Reduce Transparency treatment on top of the system setting.
    var reduceTransparency = false
    /// The outcome a send produces, the demo scenario setting of flows.md §6. Sent by default.
    var sendOutcome = SendOutcome.sent
    /// How the simulated venue answers the next confirmed order. Filled by default.
    var orderAnswer = OrderAnswer.filled
    /// The first Add funds fails, to show the Failed state.
    var addFundsFails = false

    init(scenario: HomeOverview.Scenario? = nil, increaseContrast: Bool = false, reduceTransparency: Bool = false) {
        self.scenario = scenario
        self.increaseContrast = increaseContrast
        self.reduceTransparency = reduceTransparency
    }

    init(arguments: [String]) {
        if let index = arguments.firstIndex(of: "-home-state"), arguments.indices.contains(index + 1) {
            scenario = HomeOverview.Scenario(rawValue: arguments[index + 1])
        }
        increaseContrast = arguments.contains("-increase-contrast")
        reduceTransparency = arguments.contains("-reduce-transparency")
        if let index = arguments.firstIndex(of: "-send-outcome"), arguments.indices.contains(index + 1) {
            sendOutcome = SendOutcome(rawValue: arguments[index + 1]) ?? .sent
        }
        addFundsFails = arguments.contains("-add-funds-fails")
        if let index = arguments.firstIndex(of: "-order-answer"), arguments.indices.contains(index + 1) {
            orderAnswer = OrderAnswer(rawValue: arguments[index + 1]) ?? .filled
        }
    }
}
