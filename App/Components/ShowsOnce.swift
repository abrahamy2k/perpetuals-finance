import SwiftUI
import TradingCore

extension View {
    /// A position closed in part: a figure shows its new value once, by fading in as the sheet leaves. It never counts.
    func showsOnce(_ size: Decimal) -> some View {
        modifier(ShowsOnce(size: size))
    }
}

private struct ShowsOnce: ViewModifier {
    let size: Decimal

    @State private var isShown = true
    @Environment(\.reducesMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .onChange(of: size) { _, _ in
                guard !reduceMotion else { return }
                isShown = false
                Task {
                    try? await Task.sleep(for: .milliseconds(ClosedMoment.partDelay))
                    withAnimation(.easeOut(duration: Double(ClosedMoment.part) / 1_000)) { isShown = true }
                }
            }
    }
}
