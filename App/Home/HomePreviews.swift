import SwiftUI
import TradingCore

#Preview("Default") {
    AppRoot(configuration: LaunchConfiguration(scenario: .standard))
}

#Preview("Danger") {
    AppRoot(configuration: LaunchConfiguration(scenario: .danger))
}

#Preview("Danger, AX5") {
    AppRoot(configuration: LaunchConfiguration(scenario: .danger))
        .dynamicTypeSize(.accessibility5)
}

#Preview("Default, Increase Contrast") {
    AppRoot(configuration: LaunchConfiguration(scenario: .standard, increaseContrast: true))
}

#Preview("Default, Reduce Transparency") {
    AppRoot(configuration: LaunchConfiguration(scenario: .standard, reduceTransparency: true))
}
