import DesignSystem
import SwiftUI
import TradingCore

/// The line under the finger, its point and its label: the time on a market, whose big price shows the price, and
/// price and time on a position.
struct ChartCursor: View {
    let spot: CGPoint
    let plot: CGSize
    let text: String
    /// The label goes under a point that is up where the label stands.
    let clearsPoint: Bool

    @State private var labelWidth: CGFloat = 0

    var body: some View {
        // Beside the line on the side with more room, and always inside the plot.
        let onLeft = spot.x >= plot.width / 2
        let x = onLeft ? max(0, spot.x - 9 - labelWidth) : min(spot.x + 9, max(0, plot.width - labelWidth))
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.textMuted).frame(width: 1, height: plot.height).offset(x: spot.x - 0.5)
            Circle()
                .fill(Color.textPrimary)
                .frame(width: 10, height: 10)
                .background(Circle().fill(Color.bgCanvas).padding(-2))
                .position(spot)
            Text(text)
                .textStyle(.wideCaption)
                .monospacedDigit()
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, Spacing.s4)
                .background(Color.bgCanvas.opacity(0.9), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { labelWidth = $0 }
                .offset(x: x, y: clearsPoint && spot.y < plot.height * 0.16 ? spot.y + Spacing.s8 : 0)
        }
        .accessibilityHidden(true)
    }
}

/// When a point was: `04:46`, with seconds when the range is a minute, and `Yesterday 04:46` on another day.
struct ChartClock {
    let clock: String
    let isYesterday: Bool

    init(_ date: Date, in range: ChartRange, now: Date = .now) {
        let style = Date.FormatStyle.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
        let format = range == .oneMinute ? style.second(.twoDigits) : style
        clock = date.formatted(format.locale(Locale(identifier: "en_GB")))
        isYesterday = !Calendar.current.isDate(date, inSameDayAs: now)
    }

    var text: String { isYesterday ? "Yesterday \(clock)" : clock }
}
