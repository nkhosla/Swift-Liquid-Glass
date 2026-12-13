import SwiftUI

/// Measure the controls before wrapping. These demos share the web examples'
/// gaps, including different horizontal and vertical gaps on the action row.
struct DemoFlow: Layout {
    var spacing: Double
    var rows: Double
    var centered: Bool
    init(_ spacing: Double, rows: Double? = nil, centered: Bool = true) {
        self.spacing = spacing
        self.rows = rows ?? spacing
        self.centered = centered
    }
    struct Row {
        var members: [Int] = []
        var width: Double = 0
        var height: Double = 0
    }
    func makeCache(subviews: Subviews) -> [CGSize] { subviews.map { $0.sizeThatFits(.unspecified) } }
    func lines(_ sizes: [CGSize], width: Double) -> [Row] {
        var result = [Row]()
        var row = Row()
        for (i, size) in sizes.enumerated() {
            if !row.members.isEmpty && row.width + spacing + size.width > width + 0.01 {
                result.append(row)
                row = Row()
            }
            row.width += (row.members.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.members.append(i)
        }
        if !row.members.isEmpty { result.append(row) }
        return result
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) -> CGSize {
        let groups = lines(cache, width: proposal.width ?? .infinity)
        let w = groups.map(\.width).max() ?? 0
        return CGSize(
            width: proposal.width ?? w,
            height: groups.reduce(0) { $0 + $1.height } + Double(max(0, groups.count - 1)) * rows)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) {
        var y = bounds.minY
        for row in lines(cache, width: bounds.width) {
            var x = bounds.minX + (centered ? (bounds.width - row.width) / 2 : 0)
            for i in row.members {
                subviews[i].place(
                    at: .init(x: x, y: y + row.height / 2), anchor: .leading, proposal: ProposedViewSize(cache[i]))
                x += cache[i].width + spacing
            }
            y += row.height + rows
        }
    }
}
