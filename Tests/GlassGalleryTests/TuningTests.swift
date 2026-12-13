import SwiftUI
import XCTest
import LiquidGlass
@testable import GlassGallery

final class TuningTests: XCTestCase {
    @MainActor func testAllInspectorBindingsAreIndependent() async throws {
        let all = StudioGroup.all.flatMap(\.controls)
        XCTAssertEqual(all.count, 748)
        XCTAssertEqual(all.count, Set(all.map(\.id)).count)
        var values = StudioValues()
        for dial in all {
            let base = dial.value(in: values)
            XCTAssertTrue(dial.range.contains(base), "\(dial.id) default \(base) outside \(dial.range)")
            XCTAssertGreaterThan(dial.step, 0)
            let target = base == dial.range.lowerBound ? dial.range.upperBound : dial.range.lowerBound
            dial.update(&values, to: target)
            XCTAssertEqual(dial.value(in: values), target, accuracy: 1e-7, dial.id)
            XCTAssertTrue(dial.changed(values), dial.id)
            XCTAssertEqual(all.filter { $0.changed(values) }.map(\.id), [dial.id])
            XCTAssertTrue(dial.code(values).hasPrefix(dial.id + " = "))
            dial.reset(&values)
            XCTAssertEqual(dial.value(in: values), base, dial.id)
        }
        for family in Family.all {
            let key = StudioGroup.suggested(family.id)
            XCTAssertTrue(StudioGroup.all.contains { $0.id == key }, family.title)
        }
    }

    @MainActor func testCardAndSearchAppearancesSurvivePresetsAndSwiftExport() async throws {
        var v = StudioValues()
        v.card.light.tintColor = 0xadbbee
        v.card.dark.outlineColor = 0x5522dd
        v.card.outlineWidth = 2.5
        v.searchGlass.light = 0.41
        v.searchGlass.borderAlphaDark = 0.35
        let preset = StudioPreset(name: "Indigo", values: v)
        XCTAssertEqual(preset.settings.count, 5)
        let restored = try JSONDecoder().decode(StudioPreset.self, from: JSONEncoder().encode(preset)).restore()
        XCTAssertEqual(restored.card, v.card)
        XCTAssertEqual(restored.searchOptions.appearance, v.searchGlass)
        let source = StudioGroup.code(restored)
        XCTAssertTrue(source.contains("card.light.tintColor = 0xadbbee"))
        XCTAssertTrue(source.contains("card.dark.outlineColor = 0x5522dd"))
        XCTAssertTrue(source.contains("var search = GlassSearchOptions()"))
        XCTAssertTrue(source.contains("search.appearance = searchGlass"))
        XCTAssertEqual(restored.searchGlass.optics.inner, 0.41)
        XCTAssertEqual(restored.searchGlass.optics.reflection, 0.41)
        XCTAssertEqual(restored.searchGlass.optics.caustic, 0.41)
        XCTAssertEqual(restored.searchGlass.optics.rim, 0.75)
        XCTAssertEqual(restored.searchGlass.optics.dark?.borderAlpha, 0.35)
    }

    @MainActor func testPresetsRoundTripWithoutChangingUnrelatedSettings() async throws {
        var original = StudioValues()
        original.tuning.swell.hoverGrow = 0.235
        original.tuning.control.topReflection = 0.245
        original.tuning.applyPopupLab()
        original.carousel.blurLayers = 5
        let preset = StudioPreset(name: "   Soft edges ", values: original)
        let data = try JSONEncoder().encode([preset])
        let restored = try JSONDecoder().decode([StudioPreset].self, from: data)
        XCTAssertEqual(restored, [preset])
        XCTAssertEqual(preset.name, "Soft edges")
        XCTAssertNil(preset.settings["tuning.swell.pressScale"])
        XCTAssertEqual(preset.restore().tuning, original.tuning)
        XCTAssertEqual(preset.restore().carousel.blurLayers, 5)
        XCTAssertEqual(StudioGroup.code(preset.restore()), StudioGroup.code(original))
    }

    @MainActor func testCardSettingsPersistIndependentlyOfPageSweeps() async throws {
        var values = StudioValues()
        values.labCenter.anticipation = 0
        values.labEdge.pull = 3.2
        values.sweep.wave.pull = 8.8
        let saved = values.cardSettings
        XCTAssertEqual(saved, ["labCenter.anticipation": 0, "labEdge.pull": 3.2])
        let loaded = StudioValues.gallery(saved)
        XCTAssertEqual(loaded.cardSettings, saved)
        XCTAssertEqual(loaded.sweep.wave.pull, 0)
        let code = WaveLabSettings.source(loaded, from: .left, palette: "Ocean")
        XCTAssertTrue(code.contains("wave.pull = 3.2"))
        XCTAssertTrue(code.contains("wave.cornerRadius = 38"))
        XCTAssertTrue(code.contains("wave.palette = .ocean"))
        XCTAssertFalse(code.contains("anticipation"))
        XCTAssertEqual(loaded.labCenter.anticipation, 0)
    }

    @MainActor func testOpticsTunerRoundTrip() async throws {
        var values = OpticsValues()
        let fields = OpticsValues.groups.flatMap(\.1)
        XCTAssertEqual(Set(fields.map(\.id)).count, 23)
        XCTAssertEqual(Set(OpticsValues.lensFields.map(\.id)).count, 6)
        values.card = .glisseRegular
        values.dialog = .cardBefore221
        values.dim = 0.21
        values.lens.size = 218
        for mode in [OpticsValues.Mode.lens, .card, .dialog] {
            values.mode = mode
            let json = try values.json()
            let data = Data(json.utf8)
            let record = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            if mode == .lens {
                XCTAssertEqual(try JSONDecoder().decode(GlassMagnifierOptions.self, from: data), values.lens)
                let optics = try XCTUnwrap(record["optics"] as? [String: Any])
                XCTAssertEqual(optics["bendDepth"] as? Double, values.lens.depth)
                XCTAssertEqual(optics["rimShine"] as? Double, 0.8)
                XCTAssertFalse(json.contains("00000000000004"))
            } else {
                XCTAssertEqual(try JSONDecoder().decode(GlassPanelStyle.self, from: data), values.panel)
                XCTAssertEqual(record["blur"] as? Double, values.panel.blur)
                XCTAssertEqual(record["dim"] as? Double, mode == .dialog ? values.dim : nil)
                XCTAssertTrue(values.swift().contains("style.frostedRadius = \(values.panel.frostedRadius)"))
            }
            let restored = try JSONDecoder().decode(OpticsValues.self, from: JSONEncoder().encode(values))
            XCTAssertEqual(restored, values)
            var cleared = values
            cleared.reset()
            switch mode {
            case .lens: XCTAssertEqual(cleared.lens, GlassMagnifierOptions())
            case .card: XCTAssertEqual(cleared.card, .card)
            case .dialog:
                XCTAssertEqual(cleared.dialog, .dialog)
                XCTAssertEqual(cleared.dim, 0.3)
            case .layer: break
            }
            if ProcessInfo.processInfo.environment["GLASS_SNIPPETS"] != nil {
                let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().appendingPathComponent("Verification/Output")
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try values.swift().write(
                    to: dir.appendingPathComponent(mode.rawValue.capitalized + "Settings.swift"),
                    atomically: true, encoding: .utf8)
            }
        }
    }

    @MainActor func testExportAndCenterPreset() async throws {
        var values = StudioValues()
        XCTAssertEqual(StudioGroup.code(values), "import LiquidGlass")
        XCTAssertEqual(values.sweepOptions(from: .center).wave.travel, 3.43)
        XCTAssertEqual(values.sweepOptions(from: .bottom).wave.travel, 2.28)
        values.tuning.light.on = false
        values.carousel.blurLayers = 5
        values.tuning.pull.stretchPerDrift = 0.00003
        let source = StudioGroup.code(values)
        XCTAssertTrue(source.contains("tuning.light.on = false"))
        XCTAssertTrue(source.contains("carousel.blurLayers = 5"))
        XCTAssertFalse(source.contains("GlassSearchOptions"))
        if ProcessInfo.processInfo.environment["GLASS_SNIPPETS"] != nil {
            for dial in StudioGroup.all.flatMap(\.controls) {
                dial.update(
                    &values, to: dial.baseline == dial.range.upperBound ? dial.range.lowerBound : dial.range.upperBound)
            }
            let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Verification/Output")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try StudioGroup.code(values).write(
                to: dir.appendingPathComponent("AllSettings.swift"), atomically: true, encoding: .utf8)
            var ranges: [String: [Double]] = [:]
            for control in StudioGroup.all.flatMap(\.controls) {
                ranges[control.id] = [
                    control.range.lowerBound, control.range.upperBound, control.step, control.baseline,
                ]
            }
            for control in OpticsValues.groups.flatMap(\.1) {
                ranges["panel." + control.id] = [control.range.lowerBound, control.range.upperBound, control.step]
            }
            for control in OpticsValues.lensFields {
                ranges["lens." + control.id] = [control.range.lowerBound, control.range.upperBound, control.step]
            }
            let interactive: [String: LabScale] = [
                "panel.dim": .dim, "panel.borderWidth": .borderWidth, "panel.tone.shine": .shine,
                "wave.scrub": .scrub, "mirror.gap": .gap, "mirror.size": .height,
            ]
            for (name, value) in interactive {
                ranges[name] = [value.range.lowerBound, value.range.upperBound, value.step]
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
            try encoder.encode(ranges).write(to: dir.appendingPathComponent("ControlRanges.json"))
        }
    }

    #if os(macOS)
    @MainActor func testInspectorPresentation() async throws {
        guard ProcessInfo.processInfo.environment["GLASS_INSPECTOR"] != nil else {
            throw XCTSkip("Opt-in inspector image")
        }
        _ = NSApplication.shared
        let rect = CGRect(x: 0, y: 0, width: 1080, height: 744)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        let demo = try XCTUnwrap(Demo.find("glass-button-clear"))
        var state = StudioValues()
        state.tuning.swell.hoverScale = 1.08
        let scene = HStack(spacing: 0) {
            DemoStage(demo: demo)
            Divider()
            TuningPanel(values: .constant(state), presented: .constant(true), family: "button").frame(width: 320)
                .background(.background)
        }.frame(width: rect.width, height: rect.height)
            .glassTuning(state.tuning).environment(\.colorScheme, .light)
        let host = NSHostingView(rootView: scene)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(.init(x: -4000, y: -4000))
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        try await Task.sleep(for: .milliseconds(850))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: rect))
        host.cacheDisplay(in: rect, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Verification/Output")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try png.write(to: dir.appendingPathComponent("Inspector.png"))
        for mode in OpticsValues.Mode.allCases {
            let preview = OpticsLab(initial: mode)
                .frame(width: rect.width, height: rect.height)
                .background(.background)
                .environment(\.colorScheme, .light)
                .environment(\.scenePhase, .active)
            let lab = NSHostingView(rootView: preview)
            window.contentView = lab
            try await Task.sleep(for: .milliseconds(750))
            let frame = try XCTUnwrap(lab.bitmapImageRepForCachingDisplay(in: rect))
            lab.cacheDisplay(in: rect, to: frame)
            let image = try XCTUnwrap(frame.representation(using: .png, properties: [:]))
            try image.write(to: dir.appendingPathComponent("Optics" + mode.rawValue.capitalized + ".png"))
        }
    }
    #endif
}
