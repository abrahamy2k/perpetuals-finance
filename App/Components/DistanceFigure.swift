import DesignSystem
import SwiftUI
import TradingCore

/// The DistanceMeter figure. It owns the signature rule (design-system.md §18.1): the figure takes its state's
/// style and nothing else, Safe 125/400, Caution 106/520, Danger 88/680, stepping on `duration/step` (240 ms,
/// ease out) once per state change; Reduce Motion snaps. Every meter surface uses this view, so a new surface
/// inherits the rule with no screen code: the Leverage card (T2), Review (T4), Add margin (P4) and P2.
struct DistanceFigure: View {
    enum Size {
        case full
        /// A reading in a sheet: Leverage, Review and Add margin.
        case sheet
        case display
    }

    let text: String
    let state: RiskState
    var size = Size.full
    /// text/primary, or text/secondary for a past reading (the before figure of the Add margin result).
    var color = Color.textPrimary
    /// The digits roll to a new figure the person has asked for. A figure that follows the price just changes.
    var rolls = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let axes = MeterStyle.axes(state)
        Text(text)
            // The wdth and wght axes themselves animate, as web's font-variation-settings transition does; whole
            // font styles would only snap (design-system.md §18.1). Reduce Motion snaps.
            .modifier(AxisFont(token: Self.style(.safe, size), width: Double(axes.width), weight: Double(axes.weight)))
            .foregroundStyle(color)
            .contentTransition(rolls && !reduceMotion ? .numericText() : .identity)
            .animation(reduceMotion ? nil : Self.step, value: state)
            .animation(rolls && !reduceMotion ? Self.step : nil, value: text)
    }

    /// 240 ms on ease out quart, web's curve for the same step.
    private static var step: Animation {
        let curve = MeterStyle.stepCurve
        return .timingCurve(
            curve.x1, curve.y1, curve.x2, curve.y2, duration: Double(MeterStyle.stepMilliseconds) / 1_000)
    }

    /// The size, line height and Dynamic Type curve of the figure; the axes come from the state.
    static func style(_ state: RiskState, _ size: Size) -> TextStyleToken {
        switch (size, state) {
        case (.full, .safe): .distanceFullSafe
        case (.full, .caution): .distanceFullCaution
        case (.full, .danger): .distanceFullDanger
        case (.sheet, .safe): .distanceSheetSafe
        case (.sheet, .caution): .distanceSheetCaution
        case (.sheet, .danger): .distanceSheetDanger
        case (.display, .safe): .distanceDisplaySafe
        case (.display, .caution): .distanceDisplayCaution
        case (.display, .danger): .distanceDisplayDanger
        }
    }
}

/// Archivo at given wdth and wght, animatable: SwiftUI interpolates both axes between two states and the font is
/// rebuilt on every frame of the step. Size, line height and figures follow the token.
private struct AxisFont: ViewModifier, Animatable {
    let token: TextStyleToken
    var width: Double
    var weight: Double
    @ScaledMetric private var scale: CGFloat

    init(token: TextStyleToken, width: Double, weight: Double) {
        self.token = token
        self.width = width
        self.weight = weight
        _scale = ScaledMetric(wrappedValue: 1, relativeTo: token.relativeTo)
    }

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(width, weight) }
        set {
            width = newValue.first
            weight = newValue.second
        }
    }

    func body(content: Content) -> some View {
        let size = min(token.size * scale, token.maximumSize)
        let font = Archivo.font(
            size: size, width: CGFloat(width), weight: CGFloat(weight), tabularFigures: token.usesTabularFigures)
        let target = token.lineHeight * (size / token.size)
        let natural = CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
        let extra = max(0, target - natural)
        content
            .font(Font(font))
            .lineSpacing(extra)
            .padding(.vertical, extra / 2)
    }
}
