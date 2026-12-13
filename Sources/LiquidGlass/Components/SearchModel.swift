import SwiftUI

public struct GlassSearchItem: Identifiable {
    public var value: String, label: String, description: String?
    public var icon: AnyView?
    public var keywords: [String]
    public var disabled: Bool
    public var id: String { value }
    public init(
        _ value: String, label: String? = nil, description: String? = nil, icon: AnyView? = nil,
        keywords: [String] = [], disabled: Bool = false
    ) {
        self.value = value
        self.label = label ?? value
        self.description = description
        self.icon = icon
        self.keywords = keywords
        self.disabled = disabled
    }
    static func fold(_ value: String) -> String {
        let s = value.decomposedStringWithCompatibilityMapping.unicodeScalars.filter {
            !(0x300...0x36f).contains($0.value)
        }
        return String(s).replacingOccurrences(of: "ı", with: "i").lowercased()
    }
    func rank(_ typed: String) -> Int {
        if typed.isEmpty { return 1 }
        let name = Self.fold(label)
        if name.hasPrefix(typed) { return 5 }
        if name.split(whereSeparator: { $0.isWhitespace || "-_./".contains($0) }).contains(where: {
            $0.hasPrefix(typed)
        }) {
            return 4
        }
        if name.contains(typed) { return 3 }
        if keywords.contains(where: { Self.fold($0).contains(typed) }) { return 2 }
        return 0
    }
}

public struct GlassSearchLayer: Identifiable {
    public typealias Search = @MainActor (String) async throws -> [GlassSearchItem]
    public var value: String, label: String
    public var icon: AnyView
    public var items: [GlassSearchItem]
    public var search: Search?
    public var id: String { value }
    public init(
        _ value: String, label: String? = nil, icon: AnyView, items: [GlassSearchItem] = [], search: Search? = nil
    ) {
        self.value = value
        self.label = label ?? value
        self.icon = icon
        self.items = items
        self.search = search
    }
    public init(
        _ value: String, label: String? = nil, systemImage: String, items: [GlassSearchItem] = [], search: Search? = nil
    ) {
        self.init(
            value, label: label, icon: AnyView(GlassIcon(systemImage, size: 18, strokeWidth: 1.5)), items: items,
            search: search)
    }
}

/// Appearance controls from the search lab. Its face lighting adjusts inner
/// shading, reflection and caustics together, independently of the rim.
public struct GlassSearchAppearance: Equatable, Codable, Sendable {
    public var tint = 0.74, blur = 3.5
    public var outlineAlpha = 0.13, outlineAlphaDark = 0.13, outlineWidth = 0.85
    public var borderAlpha = 0.0, borderAlphaDark = 0.0, borderWidth = 0.0
    public var shadow = 1.74, shadowSoftness = 4.17, shadowOffset = 1.82
    public var refraction = 1.0, light = 0.25, rim = 0.75, mirror = 0.25, saturation = 2.0

    public init() {}
    public var optics: GlassOptics {
        .init(
            borderColor: .white, borderAlpha: borderAlpha, borderWidth: borderWidth,
            outlineColor: .black, outlineAlpha: outlineAlpha, outlineWidth: outlineWidth,
            saturation: saturation, refraction: refraction, rim: rim, inner: light, reflection: light,
            caustic: light, mirror: mirror, shadow: shadow, shadowSoftness: shadowSoftness,
            shadowOffset: shadowOffset, shadowFlush: true,
            dark: .init(borderAlpha: borderAlphaDark, outlineAlpha: outlineAlphaDark))
    }
}

public struct GlassSearchOptions: Equatable, Sendable {
    /// Leave nil to use the field defaults. The initializer's tint, blur and optics take precedence.
    public var appearance: GlassSearchAppearance?
    /// Scales visual transitions without delaying a search provider.
    public var rate = 1.0
    var playback: Double { clamp(rate, 0.01, 10) }
    public var opening = GlassSpringParameters(mass: 7, stiffness: 586, damping: 132)
    public var closing = GlassSpringParameters(mass: 4, stiffness: 307, damping: 132)
    public var quickOpening = GlassSpringParameters(mass: 1, stiffness: 545, damping: 47)
    public var quickClosing = GlassSpringParameters(mass: 1, stiffness: 841, damping: 58)
    public var row = 0.5, rowBack = 0.248, quickRow = 0.25, quickRowBack = 0.2
    public var arriveBlur = 4.0, layersAfter = 2.0
    public var gap = 8.0, bodyMin = 120.0, melt = 0.091
    public var iconFrom = 0.7, iconTo = 0.99, iconScale = 0.4, iconBlur = 7.0
    public var flowSpeed = 44.0, flowGap = 40.0, arriveDuration = 0.149, arriveScale = 1.1
    public var maxResultsHeight = 320.0
    public var buds = GlassBudOptions()
    public init() {}
}
struct SearchRow: Identifiable {
    struct ID: Hashable { var layer, item: String }
    let item: GlassSearchItem, layer: GlassSearchLayer, score: Int
    var id: ID { .init(layer: layer.id, item: item.id) }
}
struct SearchResults {
    var rows = [SearchRow]()
    var chips = [GlassSearchLayer]()
    var root = true
    init() {}
    init(layers: [GlassSearchLayer], layer: String?, query: String, remote: [String: [GlassSearchItem]], limit: Int) {
        let typed = GlassSearchItem.fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        var seen = Set<SearchRow.ID>()
        root = layer == nil
        for l in layers where layer == nil || l.id == layer {
            let count = rows.count
            for (items, minimum) in [(l.items, 0), (remote[l.id] ?? [], 1)] {
                for item in items {
                    let score = max(minimum, item.rank(typed))
                    let row = SearchRow(item: item, layer: l, score: score)
                    if score > 0 && seen.insert(row.id).inserted { rows.append(row) }
                }
            }
            if root && rows.count > count { chips.append(l) }
        }
        rows = Array(rows.sorted { $0.score > $1.score }.prefix(max(1, limit)))
    }
    func completion(for query: String) -> String? {
        guard let top = rows.first?.item.label, !query.isEmpty, query.count < 32, top.count > query.count,
            GlassSearchItem.fold(String(top.prefix(query.count))) == GlassSearchItem.fold(query)
        else { return nil }
        return String(top.dropFirst(query.count))
    }
}
