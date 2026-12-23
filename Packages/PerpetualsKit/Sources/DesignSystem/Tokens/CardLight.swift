#if canImport(SwiftUI)
import SwiftUI

/// The glass of a card: the light of the screen's field, stronger and richer inside the card than around it. The words
/// that stand on each one keep 4.5 to 1 over the brightest point of the field.
public enum CardGlass: Sendable {
    /// The banner and the rewards. White and secondary text only: no loss, no Danger and no muted text.
    case bright
    /// A position. Loss and Danger too.
    case card
    /// A line of Home that asks for attention.
    case navy

    /// The colour under the light.
    public var base: Color {
        switch self {
        case .bright: Color(hex: 0x081D32)
        case .card: Color(hex: 0x031422)
        case .navy: Color(hex: 0x051623)
        }
    }

    /// How much of the field's image lies over it.
    public var light: Double {
        switch self {
        case .bright: 0.206
        case .card: 0.11
        case .navy: 0.07
        }
    }

    public var hasWash: Bool { self != .navy }
    public var rimOpacity: Double { self == .navy ? 0.4 : 1 }
    /// Only a card: the rail of the rewards would cut theirs into a line.
    public var hasShadow: Bool { self == .card }
}

/// The light that falls on a card, at 155 degrees.
public enum CardLight {
    /// How much richer the field's image is inside the glass.
    public static let saturation = 1.9

    /// Over the glass.
    public static var wash: [Gradient.Stop] {
        [
            .init(color: .white.opacity(0.20), location: 0),
            .init(color: .white.opacity(0.07), location: 0.14),
            .init(color: .white.opacity(0.02), location: 0.34),
            .init(color: .white.opacity(0), location: 0.60),
            .init(color: .white.opacity(0.06), location: 1),
        ]
    }

    /// Around it, 1 pt.
    public static var rim: [Gradient.Stop] {
        [
            .init(color: .white.opacity(0.80), location: 0),
            .init(color: .white.opacity(0.26), location: 0.22),
            .init(color: .white.opacity(0.10), location: 0.55),
            .init(color: .white.opacity(0.46), location: 1),
        ]
    }

    /// The same all around, under Increase Contrast.
    public static let strongRim = 0.44
}
#endif
