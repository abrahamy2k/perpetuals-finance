import DesignSystem
import SwiftUI

extension View {
    /// The ground of a screen: one field, still, behind everything that scrolls. The four tabs share one, so changing
    /// tab does not move it.
    func screenField() -> some View {
        modifier(ScreenField(isEnding: false, opacity: 1))
    }

    /// The same ground under how something ends. With Reduce Transparency it is the canvas alone.
    func endingField(opacity: Double = 1) -> some View {
        modifier(ScreenField(isEnding: true, opacity: opacity))
    }
}

private struct ScreenField: ViewModifier {
    let isEnding: Bool
    let opacity: Double

    @State private var frame = CGRect.zero
    @Environment(\.displayPreferences) private var preferences

    private var isSolid: Bool { isEnding && preferences.reduceTransparency }

    func body(content: Content) -> some View {
        content
            .environment(\.fieldPlace, FieldPlace(frame: frame, isSolid: isSolid))
            .background {
                FieldGround(isSolid: isSolid)
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .named(FieldPlace.space))
                    } action: {
                        frame = $0
                    }
                    // The keyboard too: it comes over the field and never resizes it.
                    .ignoresSafeArea()
                    .opacity(opacity)
            }
            .coordinateSpace(.named(FieldPlace.space))
    }
}
