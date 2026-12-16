import SwiftUI
import TradingCore

#Preview("Default") {
    RootView(configuration: LaunchConfiguration(scenario: .standard))
}

#Preview("Danger") {
    RootView(configuration: LaunchConfiguration(scenario: .danger))
}

#Preview("Danger, AX5") {
    RootView(configuration: LaunchConfiguration(scenario: .danger))
        .dynamicTypeSize(.accessibility5)
}

#Preview("Default, Increase Contrast") {
    RootView(configuration: LaunchConfiguration(scenario: .standard, increaseContrast: true))
}

#Preview("Default, Reduce Transparency") {
    RootView(configuration: LaunchConfiguration(scenario: .standard, reduceTransparency: true))
}
