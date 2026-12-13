import AppKit
import CoreText
import LiquidGlass
import SwiftUI

// This client sees only the shipped framework. No @testable access or SwiftPM resources.
@main struct BinarySmoke {
    @MainActor static func main() async {
        let effectsReady = await GlassRendering.prepare()
        precondition(effectsReady, "Metal source or a pipeline is unavailable")
        guard let bundle = Bundle(identifier: "dev.liquidglass.framework") else {
            fatalError("The framework is missing its resource bundle")
        }
        for name in ["Geist", "GeistMono", "CalSans"] {
            let url = bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")!
            let faces = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
            precondition(faces?.isEmpty == false, "Could not load \(name)")
        }
        let size = CGSize(width: 180, height: 100)
        let control = GlassCanvasController()
        let spec = GlassCanvasSpec(width: size.width, height: size.height) { bg, _, _, _ in
            for x in 0..<18 {
                bg.setFillColor(x.isMultiple(of: 2) ? NSColor.systemBlue.cgColor : NSColor.white.cgColor)
                bg.fill(CGRect(x: x * 10, y: 0, width: 10, height: 100))
            }
            return GlassLensState(center: CGPoint(x: 90, y: 50), size: CGSize(width: 80, height: 60))
        }
        let picture = control.render(spec)!
        precondition(picture.width == 360 && picture.height == 200 && control.stats().renders == 1)
        let wave = GlassWaveRenderer(size: size)
        precondition(wave.setScreen(picture, blur: 12))
        let style = SweepWave()
        let front = GlassWaveFront(progress: 0.16, source: .zero, size: size, style: style)
        let out = wave.render(front: front, style: style)!
        let before = picture.dataProvider!.data! as Data
        let after = out.dataProvider!.data! as Data
        precondition(out.width == picture.width && out.height == picture.height)
        precondition(before != after && Set(after).count > 32, "Expected a refracted wave")
        wave.dispose()
        control.dispose()
        print("Rendered a control lens and a wave using the framework. All shaders and fonts loaded.")
    }
}
