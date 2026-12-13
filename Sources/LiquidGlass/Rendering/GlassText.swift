import SwiftUI
import CoreText

/// A literal caption with the reference's grayscale antialiasing and line metrics.
/// The typeface, point-size multiplier and foreground style are inherited.
/// Set maxWidth for short wrapped captions. The system text renderer handles
/// other fonts, complex scripts, narrow proposals, and accessibility overrides.
@MainActor public struct GlassText: View {
    let text: String
    let size: Double
    let weight: Font.Weight
    let role: GlassTypeface
    let lineHeight: Double
    let tracking: Double
    let tabular: Bool
    let maxWidth: Double?
    let alignment: TextAlignment
    private var column = false
    private var pretty = false
    @Environment(\.glassTypography) private var typography
    @Environment(\.layoutDirection) private var direction
    @Environment(\.legibilityWeight) private var legibility
    @Environment(\.displayScale) private var displayScale
    @Environment(\.lineLimit) private var lineLimit

    public init(
        _ text: String, size: Double, weight: Font.Weight = .regular, role: GlassTypeface = .sans,
        lineHeight: Double? = nil, maxWidth: Double? = nil, alignment: TextAlignment = .center, tracking: Double = 0,
        tabular: Bool = false
    ) {
        self.text = text
        self.size = size
        self.weight = weight
        self.role = role
        self.alignment = alignment
        self.lineHeight = lineHeight ?? size * 1.5
        self.maxWidth = maxWidth
        self.tracking = tracking
        self.tabular = tabular
    }

    /// Keep a final word from sitting alone when the previous word can
    /// move with it. Useful for titles and short dialog text.
    public func avoidsWidows(_ enabled: Bool = true) -> Self {
        var value = self
        value.pretty = enabled
        return value
    }
    /// Keep the leading stroke aligned with other labels in a column.
    func inColumn() -> Self {
        var value = self
        value.column = true
        return value
    }
    private var native: some View {
        let font = typography.font(size: size, weight: weight, role: role)
        return Text(verbatim: text).font(tabular ? font.monospacedDigit() : font)
            .tracking(tracking * typography.scale)
            .multilineTextAlignment(alignment)
            .lineSpacing(max(0, (lineHeight - size * 1.3) * typography.scale))
            .frame(
                maxWidth: maxWidth.map { max(1, $0) }, minHeight: max(1, lineHeight * typography.scale),
                alignment: alignment == .leading ? .leading : alignment == .trailing ? .trailing : .center)
    }
    public var body: some View {
        if direction == .leftToRight, legibility != .bold,
            let glyphs = GlassGlyphMask.render(
                text, typography: typography, size: size, weight: weight, role: role,
                height: lineHeight, scale: displayScale, limit: maxWidth, alignment: alignment, tracking: tracking,
                column: column, tabular: tabular, pretty: pretty),
            glyphs.lines <= (lineLimit ?? Int.max)
        {
            ViewThatFits(in: .horizontal) {
                Image(decorative: glyphs.image, scale: glyphs.scale)
                    .renderingMode(.template)
                    .fixedSize()
                    .frame(width: glyphs.width, height: glyphs.height)
                    .alignmentGuide(.firstTextBaseline) { _ in return CGFloat(glyphs.firstBaseline) }
                    .alignmentGuide(.lastTextBaseline) { _ in return CGFloat(glyphs.lastBaseline) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: text))
                    .accessibilityAddTraits(.isStaticText)
                native
            }
        } else {
            native
        }
    }
}

/// Small masks are independent of ink and background, so a change of theme
/// or a pointer animation only composites existing glyphs.
final class GlassGlyphMask: Sendable {
    let image: CGImage
    let scale, width, height, firstBaseline, lastBaseline: Double
    let lines: Int
    private init(image: CGImage, scale: Double, width: Double, height: Double, first: Double, last: Double, lines: Int)
    {
        self.image = image
        self.scale = scale
        self.width = width
        self.height = height
        self.firstBaseline = first
        self.lastBaseline = last
        self.lines = lines
    }
    @MainActor private static let cache: NSCache<NSString, GlassGlyphMask> = {
        let c = NSCache<NSString, GlassGlyphMask>()
        c.totalCostLimit = 4 * 1024 * 1024
        c.countLimit = 256
        return c
    }()

    @MainActor static func render(
        _ text: String, typography t: GlassTypography, size: Double, weight: Font.Weight,
        role: GlassTypeface, height: Double, scale: Double, limit: Double?, alignment: TextAlignment,
        tracking: Double = 0, column: Bool = false, tabular: Bool = false, pretty: Bool = false
    ) -> GlassGlyphMask? {
        guard t.matchesWebWeight, t.family(role) == .reference, !text.isEmpty, text.utf8.count <= 1024,
            text.unicodeScalars.allSatisfy({ (32...0x024F).contains($0.value) || (0x2010...0x2026).contains($0.value) }
            ),
            tracking.isFinite, abs(tracking) <= size, (1...4).contains(scale), (1...192).contains(size * t.scale),
            (1...256).contains(height * t.scale), limit.map({ (1...4096).contains($0) }) ?? true
        else { return nil }
        let lineHeight = height * t.scale
        let key =
            "\(role.rawValue):\(size*t.scale):\(GlassTypography.amount(weight)):\(lineHeight):\(scale):\(limit ?? 0):\(alignment):\(tracking*t.scale):\(column):\(tabular):\(pretty):\(text)"
            as NSString
        if let found = cache.object(forKey: key) { return found }
        var font = t.coreFont(size: size, weight: weight, role: role, pixelScale: scale)
        if tabular {
            let face = CTFontDescriptorCreateCopyWithFeature(
                CTFontCopyFontDescriptor(font),
                NSNumber(value: kNumberSpacingType), NSNumber(value: kMonospacedNumbersSelector))
            font = CTFontCreateWithFontDescriptor(face, CTFontGetSize(font), nil)
        }
        var properties: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        if tracking != 0 {
            properties[NSAttributedString.Key(kCTTrackingAttributeName as String)] = tracking * t.scale * scale
        }
        let attr = NSAttributedString(string: text, attributes: properties)
        let layout = CTTypesetterCreateWithAttributedString(attr)
        var lines = [(CTLine, Double)]()
        var start = 0
        while start < attr.length {
            var count = limit.map { CTTypesetterSuggestLineBreak(layout, start, $0 * scale) } ?? attr.length
            guard count > 0, lines.count < 12 else { return nil }
            if pretty, let limit, start + count < attr.length {
                let remaining = (text as NSString).substring(from: start + count)
                if remaining.split(whereSeparator: { $0.isWhitespace }).count == 1 {
                    let current = (text as NSString).substring(with: NSRange(location: start, length: count))
                    let words = current.split(whereSeparator: { $0.isWhitespace })
                    if words.count > 1, let last = words.last {
                        let offset = current[..<last.startIndex].utf16.count
                        if CTTypesetterSuggestLineBreak(layout, start + offset, limit * scale) >= attr.length - start
                            - offset
                        {
                            count = offset
                        }
                    }
                }
            }
            let line = CTTypesetterCreateLine(layout, CFRange(location: start, length: count))
            let advance = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
            if let limit, advance > limit * scale + 0.01 { return nil }
            lines.append((line, advance))
            start += count
        }
        // Preserve fractional advances in SwiftUI layout. Round only the
        // mask's backing store so a row of buttons does not drift.
        let advance = (lines.map { $0.1 }.max() ?? 0) / scale
        let width = limit ?? (alignment == .center ? advance : ceil(advance))
        let total = lineHeight * Double(lines.count)
        guard width > 0, width <= 4096, width * total * scale * scale <= 1024 * 1024 else { return nil }
        // A centered mask with an odd pixel width can acquire a half-pixel
        // shift when the compositor snaps the outer image. Leave the measured
        // advance alone and give centered lines a whole-pixel midpoint.
        let backing = Int((ceil(width) * scale).rounded())
        let w = alignment == .center && !column ? backing + backing % 2 : backing
        let h = Int((total * scale).rounded())
        let ascent = round(CTFontGetAscent(font) / scale), descent = round(CTFontGetDescent(font) / scale)
        let inset = max(2, Int(ceil(size * t.scale * scale * 0.25)))
        let baseline = floor((lineHeight + ascent - descent) * 0.5)
        guard
            let ctx = CGContext(
                data: nil, width: w + 2 * inset, height: h + 2 * inset, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.setAllowsFontSmoothing(false)
        ctx.setShouldSmoothFonts(false)
        ctx.setAllowsFontSubpixelPositioning(true)
        ctx.setShouldSubpixelPositionFonts(true)
        ctx.setAllowsFontSubpixelQuantization(false)
        ctx.setShouldSubpixelQuantizeFonts(false)
        ctx.setFillColor(gray: 1, alpha: 1)
        for (i, row) in lines.enumerated() {
            let room = Double(w) - row.1
            // Align the origin to a pixel center for a fitted caption. This
            // keeps leading edges aligned across a column of short labels.
            let center = column && limit == nil ? floor(room / 2) + 0.5 : room / 2
            let offset = alignment == .leading ? 0 : alignment == .center ? center : room
            // Lay out wrapped captions on the same half-point grid as the
            // backing textures, then rasterize the masks at display scale.
            let grid = min(2, scale)
            let line = (Double(i) * lineHeight * grid).rounded() / grid
            let y = ((baseline + line) * scale).rounded()
            ctx.textPosition = CGPoint(x: Double(inset) + offset, y: Double(h + inset) - y)
            CTLineDraw(row.0, ctx)
        }
        guard let image = ctx.makeImage() else { return nil }
        let mask = GlassGlyphMask(
            image: image, scale: scale, width: width, height: total,
            first: baseline, last: baseline + total - lineHeight, lines: lines.count)
        cache.setObject(mask, forKey: key, cost: image.bytesPerRow * image.height)
        return mask
    }
}
