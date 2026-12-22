import DesignSystem
import SwiftUI
import TradingCore

extension View {
    /// An amount never breaks and never ends in dots. It stays on one line, and gets smaller when the line is too
    /// short. At accessibility sizes give it a line of its own first, so it rarely has to.
    func amountLine() -> some View {
        lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// A distance and "to liquidation": on one line, or one under the other at accessibility sizes, where both do not fit.
struct DistanceLine: View {
    let text: String
    let state: RiskState
    var size = DistanceFigure.Size.full
    var words = TextStyleToken.wideCaption

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.s8))
        layout {
            DistanceFigure(text: text, state: state, size: size)
            Text("to liquidation").textStyle(words).foregroundStyle(Color.textSecondaryStrong)
        }
        .amountLine()
    }
}
