import Foundation

/// Where things stand on the chart of Auto close when two of them want the same place. Heights go down from the top of
/// the plot, in points.
public enum AutoCloseLayout {
    /// Between the centres of the two grips at the least, so neither covers the other.
    public static let gripsApart = 28.0
    /// None goes past the edge of the plot.
    public static let halfGrip = 12.0
    /// A line of words.
    public static let wordsHeight = 16.0

    /// The words of a line: their top, and where they begin.
    public struct Words: Hashable, Sendable {
        public let top: Double
        public let left: Double

        public init(top: Double, left: Double) {
            self.top = top
            self.left = left
        }
    }

    /// Where each grip stands: on its line, and when the two are close both move apart. The lines stay on their price.
    public static func grips(
        lines: [AutoCloseSide: Double], direction: Direction, height: Double
    ) -> [AutoCloseSide: Double] {
        guard let take = lines[.takeProfit], let stop = lines[.stopLoss], abs(take - stop) < gripsApart else {
            return lines
        }
        let reach = halfGrip + gripsApart / 2
        let middle = min(height - reach, max(reach, (take + stop) / 2))
        // On the same height, the gains of a long are above.
        let isTakeAbove = take == stop ? direction == .long : take < stop
        return [
            .takeProfit: middle + (isTakeAbove ? -1 : 1) * gripsApart / 2,
            .stopLoss: middle + (isTakeAbove ? 1 : -1) * gripsApart / 2,
        ]
    }

    /// Whether the words of a reference, from the left up to `right`, run into those of a line.
    public static func isCovered(top: Double, right: Double, by lines: [Words]) -> Bool {
        right > 0 && lines.contains { abs($0.top - top) <= wordsHeight && right >= $0.left }
    }
}
