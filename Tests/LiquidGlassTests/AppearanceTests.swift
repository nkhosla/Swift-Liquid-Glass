import SwiftUI
import XCTest
@testable import LiquidGlass

final class AppearanceTests: XCTestCase {
    func testCardAppearanceKeepsIndependentTones() throws {
        var card = GlassCardAppearance()
        let original = card.light
        card.dark.tintColor = 0x0000ff
        card.dark.outlineColor = 0x562211
        card.dark.borderAlpha = 0.78
        card.blur = 7.5
        let copy = try JSONDecoder().decode(GlassCardAppearance.self, from: JSONEncoder().encode(card))
        XCTAssertEqual(copy, card)
        XCTAssertEqual(copy.tone(for: .light), original)
        XCTAssertEqual(copy.optics(for: .light).borderAlpha, 0)
        let optics = copy.optics(for: .dark)
        XCTAssertEqual(optics.tintColor, Color(glassHex: 0x0000ff))
        XCTAssertEqual(optics.outlineColor, Color(glassHex: 0x562211))
        XCTAssertEqual(optics.borderWidth, card.borderWidth)
        XCTAssertEqual(optics.borderAlpha, 0.78)
        XCTAssertEqual(optics.saturation, card.saturation)
    }

    @MainActor func testSearchLabAndLocalOverrides() async throws {
        var appearance = GlassSearchAppearance()
        appearance.tint = 0.33
        appearance.blur = 12
        appearance.outlineAlphaDark = 0.63
        appearance.mirror = 0.89
        var options = GlassSearchOptions()
        options.appearance = try JSONDecoder().decode(
            GlassSearchAppearance.self, from: JSONEncoder().encode(appearance))
        let tuned = GlassSearch(layers: [], label: "Search", options: options)
        XCTAssertEqual(tuned.tint, 0.33)
        XCTAssertEqual(tuned.blur, 12)
        XCTAssertEqual(tuned.optics, appearance.optics)
        let local = GlassSearch(
            layers: [], label: "Search", tint: 0, blur: 0,
            optics: .init(mirror: 0.11, dark: .init(borderAlpha: 0.44)), options: options)
        XCTAssertEqual(local.tint, 0)
        XCTAssertEqual(local.blur, 0)
        XCTAssertEqual(local.optics.mirror, 0.11)
        XCTAssertEqual(local.optics.dark?.borderAlpha, 0.44)
        XCTAssertEqual(local.optics.dark?.outlineAlpha, 0.63)
        XCTAssertEqual(local.optics.outlineAlpha, appearance.outlineAlpha)
    }

    func testGlowInterpolatesEveryFieldAndKeepsProfilesIndependent() throws {
        typealias G = GlassGlowProfile
        let paths: [WritableKeyPath<G, Double>] = [
            \.amount, \.stack, \.select, \.selectReach, \.selectSpread, \.selectLeave, \.reach, \.spread,
            \.hold, \.riseSpeed, \.fadeSpeed, \.spreadSpeed, \.cover, \.coverUntil, \.coverFadeSpeed, \.halo,
        ]
        var glow = GlassTuning.Glow()
        let narrow = CGSize(width: 80, height: 40)
        let wide = CGSize(width: 96, height: 40)
        let middle = CGSize(width: 88, height: 40)
        for (i, path) in paths.enumerated() {
            glow.wide[keyPath: path] = Double(i)
            glow.small[keyPath: path] = Double(i + 2)
            glow.morph[keyPath: path] = Double(i + 7)
            glow.morphSmall[keyPath: path] = Double(i + 13)
        }
        for popup in [false, true] {
            let long = popup ? glow.morph : glow.wide
            let short = popup ? glow.morphSmall : glow.small
            XCTAssertEqual(glow.resolved(for: narrow, morphing: popup), short)
            XCTAssertEqual(glow.resolved(for: wide, morphing: popup), long)
            let mixed = glow.resolved(for: middle, morphing: popup)
            for (i, path) in paths.enumerated() {
                XCTAssertEqual(mixed[keyPath: path], Double(i + (popup ? 10 : 1)), accuracy: 1e-10)
            }
            var brief = mixed
            brief.hold = glow.briefHold
            brief.riseSpeed = glow.briefRise
            brief.fadeSpeed = glow.briefFade
            brief.spreadSpeed = glow.briefSpread
            XCTAssertEqual(glow.resolved(for: middle, morphing: popup, brief: true), brief)
        }
        XCTAssertEqual(glow.resolved(for: narrow, choice: true), glow.wide)
        let saved = try JSONEncoder().encode(glow.morphSmall)
        XCTAssertEqual(try JSONDecoder().decode(G.self, from: saved), glow.morphSmall)
    }

    func testDefaultAndPopupProfiles() {
        let regular = GlassTuning().glow, lab = GlassTuning.popupLab.glow
        XCTAssertEqual(regular.small.reach, 0.7)
        XCTAssertEqual(regular.wide.halo, 0.35)
        XCTAssertEqual(regular.morph.amount, 3.55)
        XCTAssertEqual(regular.morphSmall.riseSpeed, 24)
        XCTAssertEqual(lab.wide.amount, regular.wide.amount)
        XCTAssertEqual(lab.small.riseSpeed, regular.small.riseSpeed)
        XCTAssertEqual(lab.morph.amount, 1.4)
        XCTAssertEqual(lab.morphSmall.riseSpeed, 9)
        for profile in [lab.small, lab.wide, lab.morph, lab.morphSmall] {
            XCTAssertEqual(profile.halo, 0.5)
            XCTAssertEqual(profile.radius(height: 40, progress: 0.5, choice: true), 88, accuracy: 1e-9)
        }
    }
}
