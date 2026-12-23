#if canImport(SwiftUI)
import SwiftUI

/// The light of a card. The words that stand on it keep 4.5 to 1, loss and Danger included.
public enum CardLight {
    /// From the top left corner to the bottom right one.
    public static var ground: [Gradient.Stop] {
        [
            .init(color: Color(hex: 0x4C555F), location: 0.06),
            .init(color: Color(hex: 0x3D4751), location: 0.12),
            .init(color: Color(hex: 0x28333F), location: 0.20),
            .init(color: Color(hex: 0x202937), location: 0.30),
            .init(color: Color(hex: 0x18232F), location: 0.45),
            .init(color: Color(hex: 0x15232E), location: 0.60),
            .init(color: Color(hex: 0x212F3A), location: 0.80),
            .init(color: Color(hex: 0x293440), location: 0.95),
        ]
    }

    /// Around it, 1 pt.
    public static var rim: [Gradient.Stop] {
        [
            .init(color: .white.opacity(0.80), location: 0),
            .init(color: .white.opacity(0.20), location: 0.22),
            .init(color: .white.opacity(0.05), location: 0.55),
            .init(color: .white.opacity(0.42), location: 1),
        ]
    }
}
#endif
