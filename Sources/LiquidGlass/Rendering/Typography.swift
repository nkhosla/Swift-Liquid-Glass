import SwiftUI
import CoreText

/// Type roles used in the documentation examples and by the component defaults.
public enum GlassTypeface: String, CaseIterable, Sendable {
    case sans, mono, display
}

/// Fonts inherit through a SwiftUI subtree, including its menus and dialogs.
/// The default typefaces are loaded directly from the package. This does not
/// register a font in the host process or modify the user's installed fonts.
public struct GlassTypography: Equatable, Sendable {
    public enum Family: Equatable, Sendable {
        case reference, system
        /// A PostScript name already available to your app.
        case custom(String)
    }
    public var sans: Family
    public var mono: Family
    public var display: Family
    public var scale: Double
    /// Compensate for platform font smoothing in the bundled Geist labels.
    /// Turn this off for the unadjusted OpenType weight.
    public var matchesWebWeight: Bool
    public init(
        sans: Family = .reference, mono: Family = .reference, display: Family = .reference, scale: Double = 1,
        matchesWebWeight: Bool = true
    ) {
        self.sans = sans
        self.mono = mono
        self.display = display
        self.scale = scale
        self.matchesWebWeight = matchesWebWeight
    }
    public static let reference = Self()
    public static let system = Self(sans: .system, mono: .system, display: .system)

    func family(_ role: GlassTypeface) -> Family {
        switch role {
        case .sans: return sans
        case .mono: return mono
        case .display: return display
        }
    }
    static func amount(_ weight: Font.Weight) -> Double {
        switch weight {
        case .ultraLight: return 100
        case .thin: return 200
        case .light: return 300
        case .medium: return 500
        case .semibold: return 600
        case .bold: return 700
        case .heavy: return 800
        case .black: return 900
        default: return 400
        }
    }

    // Core Text font descriptors can load a variable font by URL. Weight
    // axes use the OpenType 'wght' identifier on both Apple platforms.
    @MainActor private static let descriptors: [GlassTypeface: CTFontDescriptor] = {
        let names: [GlassTypeface: String] = [.sans: "Geist", .mono: "GeistMono", .display: "CalSans"]
        return names.compactMapValues { name in
            guard let url = GlassResources.bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts"),
                let list = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
            else { return nil }
            return list.first
        }
    }()
    @MainActor func coreFont(
        size: Double, weight: Font.Weight, role: GlassTypeface = .sans, pixelScale: Double = 1
    ) -> CTFont {
        let pt = max(1, size * scale)
        let descriptor: CTFontDescriptor?
        switch family(role) {
        case .reference: descriptor = Self.descriptors[role]
        case .custom(let name): descriptor = CTFontDescriptorCreateWithNameAndSize(name as CFString, pt)
        case .system: descriptor = nil
        }
        if let descriptor {
            var weighted = CTFontDescriptorCreateCopyWithVariation(
                descriptor, NSNumber(value: 0x77676874), Self.amount(weight))
            if role == .display && family(role) == .reference {
                // Core Text's first named Cal Sans instance carries GEOM=50.
                // CSS uses the variable face's default geometry and a point-size
                // optical axis, even when rasterizing on a Retina display.
                weighted = CTFontDescriptorCreateCopyWithVariation(weighted, NSNumber(value: 0x47454f4d), 0)
                weighted = CTFontDescriptorCreateCopyWithVariation(weighted, NSNumber(value: 0x6f70737a), pt)
            }
            return CTFontCreateWithFontDescriptor(weighted, pt * pixelScale, nil)
        }
        return CTFontCreateUIFontForLanguage(.system, pt * pixelScale, nil)
            ?? CTFontCreateWithName("Helvetica" as CFString, pt * pixelScale, nil)
    }

    /// Adjust the bundled variable face for small labels. Core Text's
    /// rasterizer adds more apparent stroke weight on Mac. Use the exact
    /// string advances to keep the label's width when changing the axis.
    @MainActor public func caption(_ text: String, size: Double, weight: Font.Weight = .regular, dark: Bool) -> Text {
        let nominal = Self.amount(weight)
        let plain = Text(text)
        guard matchesWebWeight, sans == .reference, let descriptor = Self.descriptors[.sans], !text.isEmpty,
            (400...600).contains(nominal), size * scale <= 18
        else {
            return plain.font(font(size: size, weight: weight))
        }
        #if os(macOS)
        let offset: Double = nominal == 400 ? 34 : dark ? 90 : 60
        #else
        let offset: Double = nominal == 400 ? 15 : 30
        #endif
        let original = coreFont(size: size, weight: weight)
        let adjusted = CTFontDescriptorCreateCopyWithVariation(
            descriptor, NSNumber(value: 0x77676874), nominal - offset)
        let current = CTFontCreateWithFontDescriptor(adjusted, max(1, size * scale), nil)
        func width(_ face: CTFont) -> Double {
            let line = NSAttributedString(
                string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): face])
            return CTLineGetTypographicBounds(CTLineCreateWithAttributedString(line), nil, nil, nil)
        }
        return plain.font(Font(current)).tracking((width(original) - width(current)) / Double(text.count))
    }

    @MainActor public func font(size: Double, weight: Font.Weight = .regular, role: GlassTypeface = .sans) -> Font {
        let pt = max(1, size * scale)
        switch family(role) {
        case .system: return .system(size: pt, weight: weight, design: role == .mono ? .monospaced : .default)
        case .custom(let name): return .custom(name, fixedSize: pt).weight(weight)
        case .reference: return Font(coreFont(size: size, weight: weight, role: role))
        }
    }
}

private enum TypographyKey: EnvironmentKey {
    static let defaultValue = GlassTypography.reference
}
public extension EnvironmentValues {
    var glassTypography: GlassTypography {
        get { self[TypographyKey.self] }
        set { self[TypographyKey.self] = newValue }
    }
}
public extension View {
    func glassTypography(_ value: GlassTypography) -> some View { environment(\.glassTypography, value) }
    func glassFont(size: Double, weight: Font.Weight = .regular, role: GlassTypeface = .sans) -> some View {
        modifier(GlassFontModifier(size: size, weight: weight, role: role))
    }
}
private struct GlassFontModifier: ViewModifier {
    var size: Double
    var weight: Font.Weight
    var role: GlassTypeface
    @Environment(\.glassTypography) private var typography
    func body(content: Content) -> some View {
        content.font(typography.font(size: size, weight: weight, role: role))
    }
}
