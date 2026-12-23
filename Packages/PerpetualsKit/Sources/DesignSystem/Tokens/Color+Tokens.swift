#if canImport(SwiftUI)
import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Raw palette, mirrored from the Figma primitives collection. Views never read these
/// directly; they read the semantic colours below. Values change in Figma first.
enum Palette {
    static let ink950 = Color(hex: 0x020F1A)
    static let ink900 = Color(hex: 0x071824)
    static let ink800 = Color(hex: 0x0E2332)
    static let ink700 = Color(hex: 0x183040)
    static let ink600 = Color(hex: 0x2A4252)

    static let teal700 = Color(hex: 0x005F67)
    static let teal600 = Color(hex: 0x007A84)
    static let teal500 = Color(hex: 0x0098A3)
    static let teal400 = Color(hex: 0x2FC2CD)
    static let teal300 = Color(hex: 0x8BE3E9)

    static let green500 = Color(hex: 0x12A866)
    static let green400 = Color(hex: 0x2BD98A)
    static let green350 = Color(hex: 0x0FDE7D)

    static let red500 = Color(hex: 0xD93A42)
    static let red400 = Color(hex: 0xFF6168)

    static let amber400 = Color(hex: 0xFFB547)
    /// The heat family. Only heat/500 is used for risk, and only for Danger.
    static let heat200 = Color(hex: 0xFFE8A0)
    static let heat300 = Color(hex: 0xFFD84D)
    static let heat400 = Color(hex: 0xFF8457)
    static let heat500 = Color(hex: 0xFF6A2B)

    static let white100 = Color(hex: 0xFFFFFF)
    static let whiteA85 = Color(hex: 0xFFFFFF, opacity: 0.85)
    static let whiteA72 = Color(hex: 0xFFFFFF, opacity: 0.72)
    static let whiteA64 = Color(hex: 0xFFFFFF, opacity: 0.64)
    static let whiteA50 = Color(hex: 0xFFFFFF, opacity: 0.50)
    static let whiteA24 = Color(hex: 0xFFFFFF, opacity: 0.24)
    static let whiteA14 = Color(hex: 0xFFFFFF, opacity: 0.14)
    static let whiteA08 = Color(hex: 0xFFFFFF, opacity: 0.08)
    static let whiteA04 = Color(hex: 0xFFFFFF, opacity: 0.04)
    static let ink925A62 = Color(hex: 0x04121E, opacity: 0.62)
    static let whiteA10 = Color(hex: 0xFFFFFF, opacity: 0.1)
    static let whiteA20 = Color(hex: 0xFFFFFF, opacity: 0.2)
    static let whiteA06 = Color(hex: 0xFFFFFF, opacity: 0.06)
    static let slate700 = Color(hex: 0x25313A)
    static let ink950A28 = Color(hex: 0x020F1A, opacity: 0.28)
    static let greyA16 = Color(hex: 0x787880, opacity: 0.16)

    static let blackA40 = Color(hex: 0x000000, opacity: 0.40)
}

// MARK: - Background

extension Color {
    public static let bgCanvas = Palette.ink950
    public static let bgRaised = Palette.ink900
    public static let bgSheet = Palette.ink800
    public static let bgScrim = Palette.blackA40
}

// MARK: - Surface

extension Color {
    public static let surfaceGlass = Palette.whiteA08
    /// The ground of a note.
    public static let surfaceNote = Palette.whiteA06
    /// A digit of the keypad.
    public static let surfaceKey = Palette.whiteA10
    public static let surfaceKeyPressed = Palette.whiteA20
    /// Lift under a quiet card.
    public static let surfaceQuiet = Palette.whiteA04
    /// Ink of a glass card, over the backdrop.
    public static let glassCardInk = Palette.ink925A62
    public static let surfaceGlassStrong = Palette.whiteA14
}

// MARK: - Brand

extension Color {
    public static let brandAccent = Palette.teal400
    public static let brandAccentSoft = Palette.teal300
}

// MARK: - Glass (Home v7 dock)

extension Color {
    /// Plate behind coin marks.
    public static let surfaceTintStrongOpaque = Palette.slate700
    /// Tint over the native glass of the dock and the + button.
    public static let glassTint = Palette.ink950A28
    public static let glassRim = Palette.whiteA14
    /// Light caught on the sides of a content card.
    public static let glassEdge = Palette.whiteA64
    /// Circle behind the Home actions (iOS Fills/Secondary).
    public static let fillSecondary = Palette.greyA16
    /// Opaque surface that replaces glass when Reduce Transparency is on.
    public static let glassFallback = Palette.ink800
    /// Border used where Increase Contrast or Reduce Transparency asks for an edge.
    public static let borderStrongOpaque = Palette.ink600
}

// MARK: - Border

extension Color {
    public static let borderSubtle = Palette.whiteA08
    public static let borderGlass = Palette.whiteA14
    public static let borderStrong = Palette.whiteA24
}

// MARK: - Text

extension Color {
    public static let textPrimary = Palette.white100
    public static let textSecondary = Palette.whiteA64
    /// Unselected dock tabs and other secondary text that sits on glass.
    public static let textSecondaryStrong = Palette.whiteA72
    public static let textMuted = Palette.whiteA50
    public static let textAccent = Palette.teal400
    public static let textGain = Palette.green350
    public static let textLoss = Palette.red400
    public static let textWarning = Palette.amber400
    /// The letters under the keypad digits.
    public static let keypadLetters = Palette.whiteA85
}

// MARK: - Fill

extension Color {
    public static let fillPrimary = Palette.teal600
    public static let fillPrimaryPressed = Palette.teal700
    public static let fillLong = Palette.green500
    public static let fillShort = Palette.red500
}

// MARK: - Risk

extension Color {
    /// Safe and Caution carry no hue: white at 64%. Only Danger has colour.
    public static let riskSafe = Palette.whiteA64
    public static let riskCaution = Palette.whiteA64
    public static let riskDanger = Palette.heat500
    /// risk/danger in the "Dark, Increase Contrast" mode: heat/400 (design-system.md, Increase Contrast).
    public static let riskDangerIncreasedContrast = Palette.heat400
    /// The meter line and ticks.
    public static let riskTrack = Palette.whiteA14
    public static let riskTick = Palette.whiteA64
}

// MARK: - Icon

extension Color {
    public static let iconPrimary = Palette.white100
    public static let iconSecondary = Palette.whiteA64
}
#endif
