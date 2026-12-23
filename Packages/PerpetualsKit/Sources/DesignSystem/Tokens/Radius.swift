#if canImport(SwiftUI)
import CoreGraphics

/// Corner radii, mirrored from the Figma Radius collection.
public enum Radius {
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    /// Glass and quiet cards.
    public static let card: CGFloat = 20
    public static let xl: CGFloat = 24

    /// Reference value only. System sheets set their own corner radius.
    public static let sheet: CGFloat = 32

    /// Fully rounded. Prefer `Capsule()` or `Circle()` over a numeric radius.
    public static let full: CGFloat = 999
}
#endif
