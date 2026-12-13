import SwiftUI
import LiquidGlass
@testable import GlassGallery

/// Fixed stage sizes used by the matching TypeScript tuner harness.
struct OpticsPlayback: View {
    let setting: String
    @State private var position = CGPoint.zero
    @State private var started = Date()
    var body: some View {
        switch setting {
        case "dialog": ArticleStage(style: .dialog, dim: 0.3).frame(width: 600, height: 560)
        case "glisse":
            TimelineView(.animation(minimumInterval: 1 / 60)) { timer in
                PanelStage(style: .glisseRegular, time: max(0, timer.date.timeIntervalSince(started)))
                    .frame(width: 600, height: 272)
            }
        default:
            let lens =
                setting == "reverse"
                ? GlassMagnifierOptions(
                    size: 180, depth: 0.8, bend: -0.7,
                    dispersion: 2.1, zoom: 1.08, blur: 0.5) : .init()
            LensStage(options: lens, position: $position).frame(width: 600, height: 420)
        }
    }
}
