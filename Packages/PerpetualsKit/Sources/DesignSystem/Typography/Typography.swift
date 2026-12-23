#if canImport(SwiftUI)
import CoreText
import SwiftUI

// MARK: - Token

/// A text style from the Figma file, with the Archivo axes and Dynamic Type behaviour it needs.
public struct TextStyleToken: Hashable, Sendable {
    /// Point size at the default Dynamic Type setting.
    public let size: CGFloat
    /// Line height at the default Dynamic Type setting. Scales with the size.
    public let lineHeight: CGFloat
    /// Archivo `wdth` axis, 62 to 125.
    public let width: CGFloat
    /// Archivo `wght` axis, 100 to 900.
    public let weight: CGFloat
    /// Letter spacing as a percentage of the point size.
    public let trackingPercent: CGFloat
    public let isUppercase: Bool
    public let usesTabularFigures: Bool
    /// System text style whose Dynamic Type curve this style follows.
    public let relativeTo: Font.TextStyle
    /// Upper bound for the scaled point size.
    public let maximumSize: CGFloat

    init(
        size: CGFloat,
        lineHeight: CGFloat,
        width: CGFloat,
        weight: CGFloat,
        trackingPercent: CGFloat = 0,
        isUppercase: Bool = false,
        usesTabularFigures: Bool = false,
        relativeTo: Font.TextStyle,
        maximumSize: CGFloat
    ) {
        self.size = size
        self.lineHeight = lineHeight
        self.width = width
        self.weight = weight
        self.trackingPercent = trackingPercent
        self.isUppercase = isUppercase
        self.usesTabularFigures = usesTabularFigures
        self.relativeTo = relativeTo
        self.maximumSize = maximumSize
    }

    /// The same style at another size, for a figure that gives up size before it gives up digits.
    public func resized(to size: CGFloat, lineHeight: CGFloat) -> TextStyleToken {
        TextStyleToken(
            size: size, lineHeight: lineHeight, width: width, weight: weight, trackingPercent: trackingPercent,
            isUppercase: isUppercase, usesTabularFigures: usesTabularFigures, relativeTo: relativeTo,
            maximumSize: maximumSize)
    }
}

// MARK: - Scale

extension TextStyleToken {
    // Display
    public static let displayAmount = TextStyleToken(
        size: 56, lineHeight: 60, width: 112, weight: 600, trackingPercent: -2,
        usesTabularFigures: true, relativeTo: .largeTitle, maximumSize: 64
    )
    public static let displayBalance = TextStyleToken(
        size: 40, lineHeight: 44, width: 112, weight: 600, trackingPercent: -2,
        usesTabularFigures: true, relativeTo: .largeTitle, maximumSize: 56
    )
    public static let displayPrice = TextStyleToken(
        size: 32, lineHeight: 36, width: 110, weight: 600, trackingPercent: -1.5,
        usesTabularFigures: true, relativeTo: .title, maximumSize: 48
    )

    // Title
    public static let titleScreen = TextStyleToken(
        size: 17, lineHeight: 22, width: 125, weight: 700, trackingPercent: 6,
        isUppercase: true, relativeTo: .headline, maximumSize: 24
    )
    /// The title of a tab's own screen: Markets, Positions, Wallet.
    public static let titleLevelOne = TextStyleToken(
        size: 28, lineHeight: 34, width: 125, weight: 550, trackingPercent: -1.5,
        relativeTo: .title, maximumSize: 49
    )
    public static let titleSection = TextStyleToken(
        size: 13, lineHeight: 16, width: 125, weight: 650, trackingPercent: 8,
        isUppercase: true, relativeTo: .footnote, maximumSize: 20
    )
    public static let titleSheet = TextStyleToken(
        size: 17, lineHeight: 22, width: 112, weight: 600,
        relativeTo: .headline, maximumSize: 26
    )

    // Label
    public static let labelTicker = TextStyleToken(
        size: 16, lineHeight: 20, width: 115, weight: 650, trackingPercent: 2,
        relativeTo: .callout, maximumSize: 26
    )
    public static let labelButton = TextStyleToken(
        size: 15, lineHeight: 20, width: 118, weight: 650, trackingPercent: 4,
        isUppercase: true, relativeTo: .subheadline, maximumSize: 22
    )
    public static let labelChip = TextStyleToken(
        size: 13, lineHeight: 16, width: 110, weight: 550,
        usesTabularFigures: true, relativeTo: .footnote, maximumSize: 20
    )

    // Body
    public static let bodyLarge = TextStyleToken(
        size: 17, lineHeight: 24, width: 100, weight: 400,
        relativeTo: .body, maximumSize: 40
    )
    public static let bodyDefault = TextStyleToken(
        size: 15, lineHeight: 20, width: 100, weight: 400,
        relativeTo: .subheadline, maximumSize: 36
    )
    public static let bodyStrong = TextStyleToken(
        size: 15, lineHeight: 20, width: 100, weight: 600,
        relativeTo: .subheadline, maximumSize: 36
    )

    // Numeric
    public static let numericDefault = TextStyleToken(
        size: 15, lineHeight: 20, width: 104, weight: 550,
        usesTabularFigures: true, relativeTo: .subheadline, maximumSize: 30
    )
    public static let numericSmall = TextStyleToken(
        size: 13, lineHeight: 16, width: 104, weight: 550,
        usesTabularFigures: true, relativeTo: .footnote, maximumSize: 26
    )

    // Caption
    public static let captionDefault = TextStyleToken(
        size: 13, lineHeight: 18, width: 100, weight: 400,
        relativeTo: .footnote, maximumSize: 30
    )
    public static let captionLegal = TextStyleToken(
        size: 12, lineHeight: 16, width: 100, weight: 400,
        relativeTo: .caption, maximumSize: 28
    )
}

// MARK: - Wide and Brand (Home v7)

/// Text styles of the Home v7 library. Wide styles (`wdth` 125) are what you read; Brand styles
/// (`wdth` 100) are what you press. Tracking is the Figma pixel value as a percentage of the size.
extension TextStyleToken {
    public static let wideBalance = TextStyleToken(
        size: 44, lineHeight: 52, width: 125, weight: 480,
        usesTabularFigures: true, relativeTo: .largeTitle, maximumSize: 64
    )
    /// The distance at the head of a position's card: Wide/Balance's axes at the size of a level one title.
    public static let wideFigure = TextStyleToken(
        size: 28, lineHeight: 32, width: 125, weight: 480, trackingPercent: -1,
        usesTabularFigures: true, relativeTo: .title, maximumSize: 64
    )
    public static let wideLabel = TextStyleToken(
        size: 14, lineHeight: 18, width: 125, weight: 450, trackingPercent: 0.15 / 14 * 100,
        relativeTo: .subheadline, maximumSize: 34
    )
    public static let wideSection = TextStyleToken(
        size: 16, lineHeight: 20, width: 125, weight: 550, trackingPercent: 0.8 / 16 * 100,
        relativeTo: .headline, maximumSize: 36
    )
    public static let wideCardTitle = TextStyleToken(
        size: 14, lineHeight: 18, width: 125, weight: 550, trackingPercent: 0.1 / 14 * 100,
        relativeTo: .subheadline, maximumSize: 34
    )
    public static let wideCaption = TextStyleToken(
        size: 13, lineHeight: 16, width: 125, weight: 450, trackingPercent: 0.15 / 13 * 100,
        relativeTo: .footnote, maximumSize: 30
    )
    public static let wideTicker = TextStyleToken(
        size: 16, lineHeight: 20, width: 125, weight: 550, trackingPercent: 0.2 / 16 * 100,
        relativeTo: .callout, maximumSize: 36
    )
    public static let wideChange = TextStyleToken(
        size: 12, lineHeight: 16, width: 125, weight: 480, trackingPercent: 0.1 / 12 * 100,
        usesTabularFigures: true, relativeTo: .caption, maximumSize: 28
    )
    public static let widePrice = TextStyleToken(
        size: 15, lineHeight: 20, width: 125, weight: 480,
        usesTabularFigures: true, relativeTo: .subheadline, maximumSize: 34
    )
    public static let wideBanner = TextStyleToken(
        size: 17, lineHeight: 22, width: 125, weight: 550, trackingPercent: 0.1 / 17 * 100,
        relativeTo: .headline, maximumSize: 38
    )
    public static let labelTag = TextStyleToken(
        size: 11, lineHeight: 14, width: 125, weight: 600, trackingPercent: 0.2 / 11 * 100,
        relativeTo: .caption2, maximumSize: 24
    )
    public static let brandTabLabel = TextStyleToken(
        size: 11, lineHeight: 12, width: 100, weight: 600,
        relativeTo: .caption2, maximumSize: 16
    )
    /// The leverage value in the Leverage sheet.
    public static let wideLeverage = TextStyleToken(
        size: 40, lineHeight: 44, width: 125, weight: 600,
        usesTabularFigures: true, relativeTo: .largeTitle, maximumSize: 64
    )
    /// Distance/Full: the distance figure steps narrower and heavier as risk rises (Safe, Caution, Danger).
    public static let distanceFullSafe = TextStyleToken(
        size: 20, lineHeight: 24, width: 125, weight: 400,
        usesTabularFigures: true, relativeTo: .title3, maximumSize: 55
    )
    public static let distanceFullCaution = TextStyleToken(
        size: 20, lineHeight: 24, width: 106, weight: 520,
        usesTabularFigures: true, relativeTo: .title3, maximumSize: 55
    )
    public static let distanceFullDanger = TextStyleToken(
        size: 20, lineHeight: 24, width: 88, weight: 680,
        usesTabularFigures: true, relativeTo: .title3, maximumSize: 55
    )
    /// Distance/Display: the position's figure on its own screen, in the same three width steps.
    public static let distanceDisplaySafe = TextStyleToken(
        size: 40, lineHeight: 44, width: 125, weight: 400,
        usesTabularFigures: true, relativeTo: .largeTitle, maximumSize: 64
    )
    public static let distanceDisplayCaution = TextStyleToken(
        size: 40, lineHeight: 44, width: 106, weight: 520,
        usesTabularFigures: true, relativeTo: .largeTitle, maximumSize: 64
    )
    public static let distanceDisplayDanger = TextStyleToken(
        size: 40, lineHeight: 44, width: 88, weight: 680,
        usesTabularFigures: true, relativeTo: .largeTitle, maximumSize: 64
    )
    /// The figure of the reading, in a sheet and on the position's own screen. Its state sets the width and the weight.
    public static let distanceSheet = TextStyleToken(
        size: 36, lineHeight: 40, width: 125, weight: 400,
        usesTabularFigures: true, relativeTo: .largeTitle, maximumSize: 64
    )
    public static let distanceScreen = TextStyleToken(
        size: 44, lineHeight: 52, width: 125, weight: 400,
        usesTabularFigures: true, relativeTo: .largeTitle, maximumSize: 64
    )
    /// Keypad digit and its letters. The keypad keeps its size under Dynamic Type, as the system keyboard does.
    public static let keypadDigit = TextStyleToken(
        size: 28, lineHeight: 32, width: 100, weight: 400,
        usesTabularFigures: true, relativeTo: .title2, maximumSize: 28
    )
    public static let keypadLetters = TextStyleToken(
        size: 10, lineHeight: 12, width: 100, weight: 600, trackingPercent: 15,
        relativeTo: .caption2, maximumSize: 10
    )
    /// Buttons: normal width, because what you press is not wide.
    public static let brandButton = TextStyleToken(
        size: 17, lineHeight: 22, width: 100, weight: 600,
        relativeTo: .headline, maximumSize: 34
    )
    public static let brandSheetTitle = TextStyleToken(
        size: 17, lineHeight: 22, width: 100, weight: 600,
        relativeTo: .headline, maximumSize: 34
    )
    public static let brandLink = TextStyleToken(
        size: 15, lineHeight: 20, width: 100, weight: 600,
        relativeTo: .subheadline, maximumSize: 34
    )
}

// MARK: - Font

/// The bundled Archivo variable font (SIL Open Font License 1.1).
public enum Archivo {
    public static let familyName = "Archivo"

    private enum Axis {
        /// OpenType tag `wght` as a four byte integer.
        static let weight = 0x7767_6874
        /// OpenType tag `wdth` as a four byte integer.
        static let width = 0x7764_7468
    }

    /// Registers the variable font shipped in this package's resource bundle for this process.
    /// Call once at launch. Returns `false` when the file is missing or registration fails.
    @discardableResult
    public static func register(fileName: String = "Archivo-Variable", bundle: Bundle? = nil) -> Bool {
        guard let url = (bundle ?? .module).url(forResource: fileName, withExtension: "ttf") else {
            return false
        }
        return CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    /// Both axes are always set: the default instance of the variable file is SemiBold, not Regular.
    public static func font(
        size: CGFloat,
        width: CGFloat,
        weight: CGFloat,
        tabularFigures: Bool = false
    ) -> CTFont {
        let variation: [NSNumber: NSNumber] = [
            NSNumber(value: Axis.weight): NSNumber(value: Double(weight)),
            NSNumber(value: Axis.width): NSNumber(value: Double(width)),
        ]
        var attributes: [CFString: Any] = [kCTFontVariationAttribute: variation]

        if tabularFigures {
            let tabular: [CFString: Any] = [
                kCTFontOpenTypeFeatureTag: "tnum",
                kCTFontOpenTypeFeatureValue: 1,
            ]
            attributes[kCTFontFeatureSettingsAttribute] = [tabular]
        }

        let base = CTFontCreateWithName(familyName as CFString, size, nil)
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        return CTFontCreateCopyWithAttributes(base, size, nil, descriptor)
    }
}

// MARK: - SwiftUI

private struct TextStyleModifier: ViewModifier {
    @ScaledMetric private var scale: CGFloat
    private let token: TextStyleToken

    init(_ token: TextStyleToken) {
        self.token = token
        _scale = ScaledMetric(wrappedValue: 1, relativeTo: token.relativeTo)
    }

    func body(content: Content) -> some View {
        let size = min(token.size * scale, token.maximumSize)
        let font = Archivo.font(
            size: size,
            width: token.width,
            weight: token.weight,
            tabularFigures: token.usesTabularFigures
        )
        let targetLineHeight = token.lineHeight * (size / token.size)
        let naturalLineHeight = CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
        let extraLeading = max(0, targetLineHeight - naturalLineHeight)

        content
            .font(Font(font))
            .tracking(size * token.trackingPercent / 100)
            .textCase(token.isUppercase ? .uppercase : nil)
            .lineSpacing(extraLeading)
            .padding(.vertical, extraLeading / 2)
    }
}

extension View {
    /// Applies a design system text style, scaled with Dynamic Type.
    public func textStyle(_ token: TextStyleToken) -> some View {
        modifier(TextStyleModifier(token))
    }
}
#endif
