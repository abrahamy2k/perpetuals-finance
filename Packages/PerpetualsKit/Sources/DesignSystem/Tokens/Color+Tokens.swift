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

    static let red500 = Color(hex: 0xD93A42)
    static let red400 = Color(hex: 0xFF6168)

    static let amber400 = Color(hex: 0xFFB547)

    static let white100 = Color(hex: 0xFFFFFF)
    static let whiteA64 = Color(hex: 0xFFFFFF, opacity: 0.64)
    static let whiteA50 = Color(hex: 0xFFFFFF, opacity: 0.50)
    static let whiteA24 = Color(hex: 0xFFFFFF, opacity: 0.24)
    static let whiteA14 = Color(hex: 0xFFFFFF, opacity: 0.14)
    static let whiteA08 = Color(hex: 0xFFFFFF, opacity: 0.08)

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
    public static let surfaceGlassStrong = Palette.whiteA14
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
    public static let textMuted = Palette.whiteA50
    public static let textAccent = Palette.teal400
    public static let textGain = Palette.green400
    public static let textLoss = Palette.red400
    public static let textWarning = Palette.amber400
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
    public static let riskSafe = Palette.green400
    public static let riskCaution = Palette.amber400
    public static let riskDanger = Palette.red400
}

// MARK: - Icon

extension Color {
    public static let iconPrimary = Palette.white100
    public static let iconSecondary = Palette.whiteA64
}
#endif
