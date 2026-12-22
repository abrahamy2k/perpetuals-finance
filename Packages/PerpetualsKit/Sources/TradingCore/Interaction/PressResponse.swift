import Foundation

/// How everything that can be pressed gives way under the finger. It is a distance and not a share: about 3 points on
/// each side, so a chip answers as a card does, and never under 94%.
public enum PressResponse {
    public static let perSide = 3.0
    public static let least = 0.94
    /// In milliseconds. A quick tap still gets its whole way in, then comes back.
    public static let inward = 100
    public static let outward = 200
    /// With Reduce Motion it dims instead of moving.
    public static let dimmed = 0.7

    /// The scale of something whose longest side is this many points.
    public static func scale(longestSide: Double) -> Double {
        guard longestSide > 0 else { return 1 }
        return max(least, 1 - 2 * perSide / longestSide)
    }

    /// How long to wait before letting go, after a press that lasted this long.
    public static func wait(afterPressOf milliseconds: Int) -> Int { max(0, inward - milliseconds) }
}
