import SwiftUI
import TradingCore

#Preview("Default") {
    StartView(configuration: LaunchConfiguration(scenario: .standard))
}

#Preview("Danger") {
    StartView(configuration: LaunchConfiguration(scenario: .danger))
}

#Preview("Danger, AX5") {
    StartView(configuration: LaunchConfiguration(scenario: .danger))
        .dynamicTypeSize(.accessibility5)
}

#Preview("Default, Increase Contrast") {
    StartView(configuration: LaunchConfiguration(scenario: .standard, increaseContrast: true))
}

#Preview("Default, Reduce Transparency") {
    StartView(configuration: LaunchConfiguration(scenario: .standard, reduceTransparency: true))
}
