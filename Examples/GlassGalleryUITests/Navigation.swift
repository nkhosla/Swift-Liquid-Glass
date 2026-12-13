import XCTest

/// Run on a dedicated iPhone simulator. These tests drive native touches and
/// keyboards and keep screenshots in the test result for visual inspection.
@MainActor final class NavigationTests: XCTestCase {
    func launch(_ example: String? = nil, _ flags: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = (example.map { ["--fixture", $0] } ?? []) + flags
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 12))
        return app
    }
    func capture(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }
    func has(_ label: String, in app: XCUIApplication, _ timeout: Double = 4) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch.waitForExistence(
            timeout: timeout)
    }
    func tap(_ label: String, in app: XCUIApplication) {
        let item = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Missing \(label)\n\(app.debugDescription.prefix(1800))")
        item.tap()
    }
    func center(_ app: XCUIApplication, x: Double = 0, y: Double = 0) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).withOffset(.init(dx: x, dy: y))
    }
    func testGalleryLaunch() {
        let app = launch()
        capture("Gallery")
        XCTAssertTrue(has("Play", in: app) || has("Button", in: app))
    }
    func testSwiftExamples() {
        let app = launch()
        tap("Show Swift example", in: app)
        XCTAssertTrue(has("ClearButtonExample.swift", in: app))
        XCTAssertTrue(has("Copy Swift", in: app))
        capture("SwiftExample")
        tap("Wrap lines", in: app)
        capture("WrappedExample")
        tap("Done", in: app)
        tap("Next example", in: app)
        tap("Show Swift example", in: app)
        XCTAssertTrue(has("TintedButtonsExample.swift", in: app))
        tap("Done", in: app)
    }
    func testTuning() {
        let app = launch()
        tap("Tune controls", in: app)
        let first = app.sliders["tuning.swell.pressScale"]
        XCTAssertTrue(first.waitForExistence(timeout: 4), String(app.debugDescription.prefix(2200)))
        capture("Tuning")
        first.adjust(toNormalizedSliderPosition: 0.78)
        let reset = app.buttons["Reset Press scale"]
        XCTAssertTrue(reset.waitForExistence(timeout: 4))
        tap("Swift code", in: app)
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'tuning.swell.pressScale ='")).firstMatch
                .waitForExistence(timeout: 4))
        capture("Export")
        tap("Done", in: app)
        reset.tap()
        XCTAssertTrue(reset.waitForNonExistence(timeout: 4))
        tap("Close tuning", in: app)
    }
    func testNamedPreset() {
        let name = "Lab " + UUID().uuidString.prefix(6)
        let app = launch()
        tap("Tune controls", in: app)
        tap("Presets", in: app)
        XCTAssertTrue(has("Prefer 120 Hz", in: app))
        tap("Popup lab", in: app)
        XCTAssertTrue(app.sliders["tuning.popupRate"].waitForExistence(timeout: 4))
        capture("Preset")
        tap("Presets", in: app)
        tap("Save preset…", in: app)
        let entry = app.alerts.textFields.firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 4))
        entry.tap()
        entry.typeText(String(name))
        app.alerts.buttons["Save"].tap()
        tap("Close tuning", in: app)
        app.terminate()
        app.launch()
        tap("Tune controls", in: app)
        tap("Presets", in: app)
        tap(String(name), in: app)
        tap("Swift code", in: app)
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'tuning.morph.carryLabel = true'"))
                .firstMatch.waitForExistence(timeout: 4))
        capture("PresetCode")
        tap("Done", in: app)
        tap("Presets", in: app)
        tap("Delete preset", in: app)
        tap(String(name), in: app)
        tap("Close tuning", in: app)
    }
    func testPlay() {
        let app = launch("glass-button-swap")
        capture("Play")
        app.buttons.firstMatch.tap()
        XCTAssertTrue(has("Pause", in: app), String(app.debugDescription.prefix(1800)))
        capture("Pause")
        app.buttons.firstMatch.tap()
        XCTAssertTrue(has("Play", in: app))
    }
    func testSelect() {
        let app = launch("glass-select-basic")
        app.buttons.firstMatch.tap()
        XCTAssertTrue(has("Express", in: app), String(app.debugDescription.prefix(1800)))
        capture("Select")
        tap("Express", in: app)
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "value == 'Express' OR label == 'Express'")).firstMatch
                .waitForExistence(timeout: 4))
        capture("Selection")
    }
    func testMenu() {
        let app = launch("glass-menu-basic")
        app.buttons.firstMatch.tap()
        XCTAssertTrue(has("Move to", in: app), String(app.debugDescription.prefix(1800)))
        capture("Menu")
        tap("Move to", in: app)
        XCTAssertTrue(has("Favourites", in: app))
        capture("Submenu")
        XCTAssertTrue(app.buttons["Favourites"].isHittable)
        tap("Favourites", in: app)
        XCTAssertTrue(has("More", in: app))
    }
    func testDialog() {
        let app = launch("glass-dialog-alert")
        app.buttons.firstMatch.tap()
        XCTAssertTrue(has("Empty the trash?", in: app), String(app.debugDescription.prefix(2000)))
        capture("Alert")
        center(app, y: -240).tap()
        XCTAssertTrue(app.buttons["Cancel"].isHittable)
        tap("Cancel", in: app)
        XCTAssertTrue(has("Empty Trash", in: app))
        capture("Closed")
    }
    func testSearch() {
        let app = launch("glass-search-basic")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        center(app).tap()
        let buds = app.buttons["Apps"]
        XCTAssertTrue(buds.waitForExistence(timeout: 6))
        XCTAssertTrue(buds.isHittable)
        capture("Buds")
        field.typeText("hijri")
        XCTAssertTrue(has("Calendar", in: app), String(app.debugDescription.prefix(2000)))
        capture("Results")
        tap("Calendar", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 4))
    }
    func testInputRules() {
        let app = launch("glass-input-validation")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        XCTAssertEqual(field.value as? String, "you@example.com")
        tap("Check", in: app)
        XCTAssertTrue(has("Valid address", in: app))
        tap("Clear address", in: app)
        tap("Check", in: app)
        XCTAssertTrue(has("Enter an address", in: app))
        tap("Focus", in: app)
        field.typeText("hello")
        field.typeText(" ")
        XCTAssertEqual(field.value as? String, "hello")
        tap("Check", in: app)
        XCTAssertTrue(has("Check the address", in: app))
        capture("Validation")
        tap("Reset", in: app)
        XCTAssertEqual(field.value as? String, "you@example.com")
        tap("Check", in: app)
        XCTAssertTrue(has("Valid address", in: app))
    }
    func testForm() {
        let app = launch("glass-input-basic")
        tap("Subscribe", in: app)
        XCTAssertTrue(has("Enter your email address.", in: app))
        capture("Error")
        let field = app.textFields.firstMatch
        XCTAssertLessThanOrEqual(field.frame.width, app.frame.width)
        XCTAssertLessThan(field.frame.height, 72)
        field.tap()
        field.typeText("test@example.com")
        tap("Subscribe", in: app)
        XCTAssertTrue(has("Subscribed", in: app))
    }
    func testAccordion() {
        let app = launch("glass-accordion-tiles")
        tap("Who may leave the fast?", in: app)
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'The sick'")).firstMatch.waitForExistence(
                timeout: 5))
        capture("Accordion")
    }
    func testTabs() {
        let app = launch("glass-tabs-basic")
        tap("Year", in: app)
        XCTAssertTrue(has("Distance this year", in: app))
        capture("Tabs")
    }
    func testSlide() {
        let app = launch("glass-slide-to-confirm-compact")
        center(app, x: -80).press(forDuration: 0.22, thenDragTo: center(app, x: 90))
        let control = app.otherElements["example.glass-slide-to-confirm-compact"].firstMatch
        XCTAssertTrue(
            XCTWaiter.wait(
                for: [
                    XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Sent"), object: control)
                ], timeout: 7) == .completed, String(app.debugDescription.prefix(1600)))
        capture("Confirmed")
        XCTAssertTrue(
            XCTWaiter.wait(
                for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0%"), object: control)],
                timeout: 7) == .completed, String(app.debugDescription.prefix(1500)))
        capture("Reset")
    }
    func testUploadAndRetry() {
        let app = launch("glass-toast-types")
        tap("Promise", in: app)
        XCTAssertTrue(has("Uploading photos…", in: app))
        XCTAssertTrue(has("Photos uploaded", in: app, 6))
        tap("Promise", in: app)
        XCTAssertTrue(has("Upload failed", in: app, 6))
        capture("UploadFailed")
        tap("Retry", in: app)
        XCTAssertTrue(has("Uploading photos…", in: app))
        XCTAssertTrue(has("Photos uploaded", in: app, 6))
        XCTAssertTrue(app.buttons["Retry"].waitForNonExistence(timeout: 4))
        capture("UploadRetry")
    }
    func testToast() {
        let app = launch("glass-toast-basic")
        let notify = app.buttons["Notify"]
        notify.tap()
        notify.tap()
        XCTAssertTrue(has("Message sent", in: app))
        app.staticTexts["Message sent"].firstMatch.tap()
        XCTAssertTrue(has("Show less", in: app))
        XCTAssertTrue(has("Event created", in: app))
        capture("List")
        tap("Clear", in: app)
    }
    func testToastSwipeDismissal() {
        let app = launch("glass-toast-basic")
        app.buttons["Notify"].tap()
        let title = app.staticTexts["Event created"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let origin = title.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5))
        origin.press(forDuration: 0.3, thenDragTo: origin.withOffset(CGVector(dx: 190, dy: 2)))
        XCTAssertTrue(title.waitForNonExistence(timeout: 3))
        capture("Swipe")
    }
    func testMenuOptions() {
        let app = launch("glass-menu-options")
        app.buttons.firstMatch.tap()
        tap("Preview", in: app)
        tap("Size", in: app)
        XCTAssertTrue(app.buttons["Preview"].isSelected)
        XCTAssertTrue(app.buttons["Size"].isSelected)
        capture("Radio")
        tap("Refresh", in: app)
    }
    func testMenuCommands() {
        let app = launch("glass-menu-commands")
        tap("Draft actions", in: app)
        tap("Sync draft", in: app)
        XCTAssertTrue(has("Draft synced", in: app))
        XCTAssertTrue(app.buttons["Sync draft"].waitForNonExistence(timeout: 4))
        tap("Draft actions", in: app)
        tap("Pin draft", in: app)
        XCTAssertTrue(has("Draft pinned", in: app))
        XCTAssertTrue(app.buttons["Sync draft"].isHittable)
        capture("Command menu")
        center(app, y: -180).tap()
        XCTAssertTrue(app.buttons["Sync draft"].waitForNonExistence(timeout: 4))
        tap("Sheet", in: app)
        tap("Draft actions", in: app)
        XCTAssertTrue(has("Sync draft", in: app))
        capture("Command sheet")
        tap("Move draft", in: app)
        XCTAssertTrue(has("Inbox", in: app))
        capture("Sheet submenu")
        tap("Back", in: app)
        tap("Sync draft", in: app)
        XCTAssertTrue(has("Draft synced", in: app))
        XCTAssertTrue(app.buttons["Sync draft"].waitForNonExistence(timeout: 5))
    }
    func testDropdown() {
        let app = launch("glass-dropdown-menu-basic")
        app.buttons.firstMatch.tap()
        XCTAssertTrue(has("Duplicate", in: app))
        capture("Morph")
        tap("Duplicate", in: app)
        XCTAssertTrue(has("Options", in: app))
    }
    func testPopover() {
        let app = launch("glass-popover-basic")
        app.buttons.firstMatch.tap()
        XCTAssertTrue(has("Tonight at 8", in: app))
        capture("Popover")
        tap("Tonight at 8", in: app)
        XCTAssertTrue(app.buttons["Tonight at 8"].waitForExistence(timeout: 3))
    }
    func testDialogRetry() {
        let app = launch("glass-dialog-async")
        tap("Publish draft", in: app)
        tap("Fail the next attempt", in: app)
        tap("Publish", in: app)
        XCTAssertTrue(has("Publishing…", in: app, 1.4))
        XCTAssertFalse(app.buttons["Cancel"].firstMatch.isEnabled)
        XCTAssertTrue(has("The draft is still here. Try again.", in: app))
        capture("RetryDialog")
        tap("Retry", in: app)
        XCTAssertTrue(has("Published", in: app, 6))
        tap("Published", in: app)
        tap("Publish draft", in: app)
        tap("Cancel", in: app)
        XCTAssertTrue(has("Publish draft", in: app))
    }
    func testDialogEdit() {
        let app = launch("glass-dialog-basic")
        app.buttons.firstMatch.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        field.typeText(" 2027")
        capture("Edit")
        tap("Save", in: app)
        XCTAssertTrue(has("Spring launch 2027", in: app))
    }
    func testDialogInline() {
        let app = launch("glass-dialog-inline")
        tap("Share album", in: app)
        XCTAssertTrue(has("Copy Link", in: app))
        capture("Inline")
        tap("Not Now", in: app)
    }
    func testGroup() {
        let app = launch("glass-button-group-vertical")
        tap("Zoom in", in: app)
        XCTAssertTrue(has("Zoom 4", in: app))
        capture("Group")
        tap("My location", in: app)
        XCTAssertTrue(has("Zoom 3", in: app))
    }
    func testCarousel() throws {
        let app = launch("glass-carousel-basic")
        tap("Slide 4", in: app)
        XCTAssertTrue(app.buttons["Slide 4"].isSelected)
        capture("Carousel movement")
        // A swipe during travel intentionally interrupts the spring. Let it
        // reach slide four before testing a full single-page drag.
        Thread.sleep(forTimeInterval: 2.1)
        capture("Carousel")
        center(app, x: 120).press(forDuration: 0.18, thenDragTo: center(app, x: -130))
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertTrue(app.buttons["Slide 5"].isSelected, String(app.debugDescription.suffix(1800)))
        capture("After swipe")
    }
    func testLiveBackdrop() {
        let app = launch("glass-backdrop-basic")
        let lens = app.buttons["Magnifying lens"].firstMatch
        XCTAssertTrue(lens.waitForExistence(timeout: 4), String(app.debugDescription.prefix(1800)))
        XCTAssertEqual(lens.value as? String, "High zoom")
        let original = lens.frame.midY
        capture("Live backdrop")
        lens.tap()
        XCTAssertEqual(lens.value as? String, "Low zoom")
        center(app).press(forDuration: 0.12, thenDragTo: center(app, x: 50, y: -154))
        XCTAssertLessThan(lens.frame.midY, original - 80)
        let scroll = app.scrollViews["swatches"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 3))
        let offset = app.staticTexts["Iris"].firstMatch.frame.midY
        center(app, x: -116, y: 180).press(forDuration: 0.12, thenDragTo: center(app, x: -116, y: -124))
        Thread.sleep(forTimeInterval: 0.35)
        XCTAssertLessThan(app.staticTexts["Iris"].firstMatch.frame.midY, offset - 40)
        capture("Scrolled backdrop")
        tap("Center lens", in: app)
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(lens.value as? String, "High zoom")
        XCTAssertEqual(lens.frame.midY, original, accuracy: 2)
    }
    func testReel() {
        let app = launch("glass-date-reel-basic")
        tap("Monday, 9:00", in: app)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Monday' AND label != 'Monday, 9:00'"))
                .firstMatch.waitForExistence(timeout: 3))
        capture("Monday")
        center(app, x: 0, y: 4).press(forDuration: 0.16, thenDragTo: center(app, x: 0, y: -74))
        capture("Wheel")
    }
    func testSwitchTapAndDrag() {
        let app = launch("switch")
        let control = app.switches.firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: 4), String(app.debugDescription.prefix(1800)))
        XCTAssertEqual(control.value as? String, "1")
        center(app, x: 34).tap()
        XCTAssertEqual(control.value as? String, "0")
        capture("Switch off")
        center(app, x: -77).press(forDuration: 0.16, thenDragTo: center(app, x: -47))
        XCTAssertEqual(control.value as? String, "1")
        capture("Switch drag")
    }
    func testCheckboxCaptionAndCircle() {
        let app = launch("checkbox")
        let checked = app.switches["Remember this device"].firstMatch
        let circle = app.switches["Circle"].firstMatch
        XCTAssertTrue(checked.waitForExistence(timeout: 4), String(app.debugDescription.prefix(1800)))
        XCTAssertTrue(circle.exists)
        XCTAssertEqual(checked.value as? String, "1")
        XCTAssertEqual(circle.value as? String, "0")
        checked.tap()
        XCTAssertEqual(checked.value as? String, "0")
        circle.coordinate(withNormalizedOffset: .init(dx: 0.14, dy: 0.5)).tap()
        XCTAssertEqual(circle.value as? String, "1")
        capture("Checkbox")
    }
    func testSlider() {
        let app = launch("range-slider")
        center(app, x: -32, y: 14).press(forDuration: 0.2, thenDragTo: center(app, x: 100, y: 14))
        let value = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Brightness'")).firstMatch
        XCTAssertTrue(value.waitForExistence(timeout: 3))
        XCTAssertGreaterThan(Double(value.value as? String ?? "") ?? 0, 58)
        capture("Slider")
    }
    func testCanvas() {
        let app = launch("glass-canvas-basic")
        let lens = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Frequency' AND value CONTAINS 'hertz'")
        ).firstMatch
        XCTAssertTrue(lens.waitForExistence(timeout: 5), String(app.debugDescription.prefix(2500)))
        let start = lens.value as? String
        capture("CanvasIdle")
        lens.coordinate(withNormalizedOffset: .init(dx: 0.52, dy: 0.5)).press(
            forDuration: 0.14,
            thenDragTo: lens.coordinate(withNormalizedOffset: .init(dx: 0.78, dy: 0.5)))
        XCTAssertNotEqual(lens.value as? String, start)
        let frost = app.sliders.matching(NSPredicate(format: "label == 'Resting frost'")).firstMatch
        XCTAssertTrue(frost.waitForExistence(timeout: 3), String(app.debugDescription.suffix(1900)))
        let restingValue = frost.value as? String
        frost.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertNotEqual(frost.value as? String, restingValue)
        capture("CanvasEdited")
        tap("Reset", in: app)
        XCTAssertEqual(lens.value as? String, start)
        XCTAssertEqual(frost.value as? String, restingValue)
    }
    func testJoinedGlass() {
        let app = launch("glass-surface-basic")
        let lens = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Round lens' AND value CONTAINS '%'")
        ).firstMatch
        XCTAssertTrue(lens.waitForExistence(timeout: 5), String(app.debugDescription.prefix(2700)))
        let start = lens.value as? String
        capture("Joined")
        lens.coordinate(withNormalizedOffset: .init(dx: 0.62, dy: 0.5)).press(
            forDuration: 0.12,
            thenDragTo: lens.coordinate(withNormalizedOffset: .init(dx: 0.88, dy: 0.5)))
        XCTAssertNotEqual(lens.value as? String, start)
        let frost = app.sliders.matching(NSPredicate(format: "label == 'Pane frost'")).firstMatch
        XCTAssertTrue(frost.waitForExistence(timeout: 3))
        let initial = frost.value as? String
        frost.adjust(toNormalizedSliderPosition: 0.85)
        XCTAssertNotEqual(frost.value as? String, initial)
        capture("Apart")
        tap("Reset", in: app)
        XCTAssertEqual(lens.value as? String, start)
        XCTAssertEqual(frost.value as? String, initial)
    }
    func testOpticsMagnifier() {
        let app = launch("glass-lab-basic")
        tap("Lens", in: app)
        let lens = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Magnifier'")).firstMatch
        XCTAssertTrue(lens.waitForExistence(timeout: 5), String(app.debugDescription.prefix(2400)))
        let before = lens.value as? String
        let point = lens.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        point.press(forDuration: 0.15, thenDragTo: point.withOffset(.init(dx: 72, dy: 45)))
        XCTAssertNotEqual(lens.value as? String, before)
        capture("Magnifier")
        let slider = app.sliders.matching(NSPredicate(format: "label == 'Size'")).firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 4))
        slider.adjust(toNormalizedSliderPosition: 0.8)
        XCTAssertTrue(has("Reset Size", in: app))
        tap("View code", in: app)
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'GlassMagnifierOptions'")).firstMatch
                .waitForExistence(timeout: 4))
        tap("JSON", in: app)
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'rimShine'")).firstMatch.waitForExistence(
                timeout: 4))
        capture("LensJSON")
        tap("Done", in: app)
        tap("Reset all", in: app)
        XCTAssertEqual(lens.value as? String, before)
    }
    func testOpticsPanels() {
        let app = launch("glass-lab-basic")
        tap("Card", in: app)
        let choices = app.buttons["optics.presets"]
        XCTAssertTrue(choices.waitForExistence(timeout: 5), String(app.debugDescription.suffix(2600)))
        choices.tap()
        tap("Glisse · Regular", in: app)
        capture("Glisse")
        tap("View code", in: app)
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'style.frostedRadius = 32'")).firstMatch
                .waitForExistence(timeout: 4))
        tap("Done", in: app)
        tap("Dialog", in: app)
        XCTAssertTrue(has("Publish this article?", in: app))
        capture("OpticsDialog")
        tap("Not yet", in: app)
        XCTAssertTrue(has("Open the dialog", in: app))
        tap("Open the dialog", in: app)
        XCTAssertTrue(has("Publish this article?", in: app))
        tap("Publish", in: app)
        XCTAssertTrue(has("Open the dialog", in: app))
    }
    func testMirrorLab() {
        let app = launch("glass-mirror-basic")
        tap("Reset", in: app)
        let gap = app.sliders.matching(NSPredicate(format: "label == 'Distance'")).firstMatch
        XCTAssertTrue(gap.waitForExistence(timeout: 5))
        let initial = gap.value as? String
        gap.adjust(toNormalizedSliderPosition: 0.36)
        XCTAssertNotEqual(gap.value as? String, initial)
        tap("Color #2F6BFF", in: app)
        XCTAssertTrue(has("#2F6BFF", in: app))
        tap("Below", in: app)
        XCTAssertTrue(app.buttons["Below"].isSelected)
        capture("Reflected")
        tap("Hide objects", in: app)
        tap("Reset", in: app)
        XCTAssertTrue(has("#FF9330", in: app))
        XCTAssertTrue(app.buttons["Above"].isSelected)
        XCTAssertEqual(gap.value as? String, initial)
        capture("Mirror default")
    }
    func testWaveLab() {
        let app = launch("glass-wave-lab-basic")
        tap("Center", in: app)
        let slider = app.sliders.matching(NSPredicate(format: "label == 'Still frame'")).firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 4))
        capture("WaveIdle")
        tap("Buy $20 tokens", in: app)
        XCTAssertTrue(has("Processing...", in: app, 1))
        XCTAssertTrue(has("Done", in: app, 5))
        capture("WavePlayed")
        tap("Done", in: app)
        XCTAssertTrue(has("Buy $20 tokens", in: app))
        tap("Horizontal", in: app)
        slider.adjust(toNormalizedSliderPosition: 0.22)
        capture("WaveScrub")
        tap("Reset playback", in: app)
        tap("Center", in: app)
        XCTAssertTrue(has("Buy $20 tokens", in: app))
    }
    func testRipple() {
        let app = launch("glass-sweep-ripple")
        let slider = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Pull'")).firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        let start = slider.coordinate(withNormalizedOffset: .init(dx: 0.1, dy: 0.77))
        let finish = slider.coordinate(withNormalizedOffset: .init(dx: 0.78, dy: 0.77))
        capture("Flat picture")
        start.press(forDuration: 0.2, thenDragTo: finish)
        XCTAssertGreaterThan(Double(slider.value as? String ?? "") ?? 0, 50)
        capture("Pulled picture")
        app.buttons["Ripple"].firstMatch.tap()
        let flat = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Pull' AND value == '0'"))
            .firstMatch
        XCTAssertTrue(flat.waitForExistence(timeout: 3), String(app.debugDescription.prefix(2000)))
        tap("Reset", in: app)
        capture("Flat reset")
    }
    func testSweep() {
        let app = launch("glass-sweep-options")
        tap("Play", in: app)
        XCTAssertTrue(has("Page two", in: app, 6))
        capture("Sweep")
    }
    func testSlideSweep() {
        let app = launch("glass-slide-to-confirm-sweep")
        center(app, x: -130, y: 10).press(forDuration: 0.22, thenDragTo: center(app, x: 140, y: 10))
        XCTAssertTrue(has("Published", in: app, 8), String(app.debugDescription.prefix(1800)))
        capture("Published")
        tap("Reset", in: app)
        XCTAssertTrue(has("Draft", in: app))
    }
    func testBand() {
        let app = launch("glass-sweep-wave")
        tap("Band", in: app)
        tap("Play", in: app)
        XCTAssertTrue(has("Page two", in: app, 8))
        capture("Band")
    }
    func testAction() {
        let app = launch("glass-action-button-basic")
        tap("Deploy to production", in: app)
        XCTAssertTrue(has("Deployed", in: app, 8))
        capture("Success")
        tap("Start over", in: app)
        XCTAssertTrue(has("Deploy to production", in: app))
    }
}
