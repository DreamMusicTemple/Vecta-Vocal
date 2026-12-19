// Vektur Vocal - interaction tests: every kind of control on the pages people reported as unresponsive
// (Layers cards, Chords, Studio live input, Vekturs recorder). Each test touches a control the way a finger
// does and checks that its value or state changed.
// Dream Music Temple
import XCTest

final class InteractionUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true   // report every unresponsive control, not just the first
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["LAYERS"].waitForExistence(timeout: 45), "the main interface did not appear")
        // Microphone permission, if the live input test asks for it
        addUIInterruptionMonitor(withDescription: "Permission") { alert in
            for title in ["Allow", "OK", "Allow While Using App"] where alert.buttons[title].exists {
                alert.buttons[title].tap(); return true
            }
            return false
        }
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "interact-\(name)"
        a.lifetime = .keepAlways
        add(a)
    }

    private func tab(_ title: String) {
        let button = app.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no \(title) tab")
        let screen = app.windows.firstMatch.frame
        var tries = 0
        while !button.isHittable && tries < 8 {
            let bar = app.scrollViews.containing(.button, identifier: title).firstMatch
            if button.frame.midX > screen.midX { bar.swipeLeft(velocity: .slow) } else { bar.swipeRight(velocity: .slow) }
            tries += 1
        }
        button.tap()
    }

    private func any(_ format: String, _ args: CVarArg...) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: format, argumentArray: args))
    }

    /// Scrolls the page until the element can be touched.
    private func reveal(_ e: XCUIElement, _ name: String) -> Bool {
        var n = 0
        // above the visible area: scroll back; below it: scroll on
        while !(e.exists && e.isHittable) && n < 16 {
            if e.exists && e.frame.maxY < app.windows.firstMatch.frame.midY { app.swipeDown(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            n += 1
        }
        if !(e.exists && e.isHittable) {
            let tree = XCTAttachment(string: "\(name)\nexists=\(e.exists) frame=\(e.exists ? "\(e.frame)" : "-")\n\n" + app.debugDescription)
            tree.name = "tree-\(name)"; tree.lifetime = .keepAlways; add(tree)
            shot("unreachable-\(name)")
            XCTFail("\(name) never became touchable"); return false
        }
        return true
    }

    private func value(_ e: XCUIElement) -> String { (e.value as? String) ?? "" }

    /// Drags a knob upward like a finger and checks its value changed.
    private func turn(_ knob: XCUIElement, _ name: String) {
        guard reveal(knob, name) else { return }
        let before = value(knob)
        let start = knob.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -80)))
        let after = value(knob)
        XCTAssertNotEqual(before, after, "\(name) did not turn (stayed \(before))")
    }

    /// Taps a switch and checks it changed.
    private func flip(_ toggle: XCUIElement, _ name: String) {
        guard reveal(toggle, name) else { return }
        let before = value(toggle)
        toggle.tap()
        let after = value(toggle)
        XCTAssertNotEqual(before, after, "\(name) did not switch (stayed \(before))")
    }

    func testLayersCardsLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("layers-landscape")
        testLayersCards()
        XCUIDevice.shared.orientation = .portrait
    }

    func testLayersCards() {
        tab("LAYERS")
        shot("layers-before")
        for layer in [2, 3, 4, 1] {
            let select = app.buttons["Edit layer \(layer)"]
            guard reveal(select, "Edit layer \(layer)") else { continue }
            select.tap()
            XCTAssertTrue(any("label CONTAINS[c] %@", "Layer \(layer) shaping").firstMatch.waitForExistence(timeout: 3),
                          "tapping L\(layer) did not select layer \(layer)")
            app.swipeDown(velocity: .fast)
        }
        // On switches and Level knobs: one per card, in layer order
        let ons = any("elementType == %d AND label == %@", XCUIElement.ElementType.button.rawValue, "On")
        let levels = any("label == %@", "Level")
        for i in 0..<4 {
            app.swipeDown(velocity: .fast)
            flip(ons.element(boundBy: i), "L\(i + 1) On")
            turn(levels.element(boundBy: i), "L\(i + 1) Level")
        }
        // Engine menu on L2 opens
        let engine = any("label ENDSWITH %@", "Engine").element(boundBy: 1)
        if reveal(engine, "L2 engine menu") {
            engine.tap()
            let opened = app.buttons["Articulatory"].waitForExistence(timeout: 3) || app.buttons["Formant"].waitForExistence(timeout: 1)
            XCTAssertTrue(opened, "L2 engine menu did not open")
            shot("layers-engine-menu")
            if opened { app.buttons["Formant"].firstMatch.tap() }
        }
        shot("layers-after")
    }

    /// The Layers cards in every theme that draws artwork (the default theme draws none).
    func testLayersCardsInImageThemes() {
        for theme in ["nature", "mecha", "alien", "savanna", "blueprint", "metal"] {
            app.terminate()
            app.launchArguments = ["-vv.theme", theme]
            app.launch()
            XCTAssertTrue(app.buttons["LAYERS"].waitForExistence(timeout: 45), "\(theme): interface did not appear")
            tab("LAYERS")
            app.swipeDown(velocity: .fast)
            let select = app.buttons["Edit layer 2"]
            if reveal(select, "\(theme) Edit layer 2") {
                select.tap()
                XCTAssertTrue(any("label CONTAINS[c] %@", "Layer 2 shaping").firstMatch.waitForExistence(timeout: 3),
                              "\(theme): tapping L2 did not select layer 2")
            }
            app.swipeDown(velocity: .fast)
            flip(any("elementType == %d AND label == %@", XCUIElement.ElementType.button.rawValue, "On").element(boundBy: 0), "\(theme) L1 On")
            turn(any("label == %@", "Level").element(boundBy: 0), "\(theme) L1 Level")
            shot("theme-\(theme)-layers")
        }
    }

    func testChordsPage() {
        tab("CHORDS")
        shot("chords-before")
        let generate = app.buttons.matching(NSPredicate(format: "label ==[c] %@", "Generate")).firstMatch
        if reveal(generate, "Generate") { generate.tap() }
        // Generate may start playback, so the transport button reads Play or Stop: check that a tap flips it.
        let transport = app.buttons.matching(NSPredicate(format: "label ==[c] 'Play' OR label ==[c] 'Stop'")).firstMatch
        if reveal(transport, "Chords Play/Stop") {
            let before = transport.label
            transport.tap()
            let flipped = app.buttons.matching(NSPredicate(format: "label ==[c] %@", before.lowercased() == "play" ? "Stop" : "Play")).firstMatch
            XCTAssertTrue(flipped.waitForExistence(timeout: 3), "chords \(before) did not respond")
            if flipped.exists { flipped.tap() }
        }
        for name in ["Density", "Humanise", "Naturalise", "Legato smoother", "Octave"] {
            app.swipeDown(velocity: .fast)
            turn(any("label == %@", name).firstMatch, "Chords \(name)")
        }
        flip(any("label == %@", "Bass note").firstMatch, "Bass note")
        flip(any("label == %@", "Follow host").firstMatch, "Follow host")
        let chord = any("label BEGINSWITH %@", "Chord 2").firstMatch
        if reveal(chord, "Chord 2 in the progression") {
            chord.tap()
            XCTAssertTrue(any("label ==[c] %@", "Split").firstMatch.waitForExistence(timeout: 3), "tapping a chord did not open the editor")
        }
        for title in ["Re-roll", "Split", "Reset chord"] {
            let b = any("label ==[c] %@", title).firstMatch
            if reveal(b, title) { b.tap() }
        }
        shot("chords-after")
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testStudioLiveInput() {
        tab("STUDIO")
        let live = app.buttons["Live input"]
        guard reveal(live, "Live input") else { return }
        let before = value(live)
        live.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        sleep(3)
        let notice = any("label CONTAINS[c] %@", "input").matching(NSPredicate(format: "elementType == %d", XCUIElement.ElementType.staticText.rawValue))
        shot("studio-live-input")
        print("LIVE_INPUT: before=\(before) after=\(value(live)) texts=\(notice.allElementsBoundByIndex.prefix(4).map(\.label))")
        XCTAssertNotEqual(before, value(live), "Live input did not switch on (a notice may say why; see screenshot)")
    }

    func testVekturRecordAndPlay() {
        tab(app.buttons["VEKTURS"].exists ? "VEKTURS" : "VECTORS")
        let record = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "of vector movement")).firstMatch
        // The pad takes drags as pad movement, so scroll with a finger beside it, as a person does.
        let pad = any("label == %@", "Vector pad").firstMatch
        var n = 0
        while !(record.exists && record.isHittable) && n < 8 && pad.exists {
            let low = pad.coordinate(withNormalizedOffset: CGVector(dx: -0.06, dy: 0.95))
            low.press(forDuration: 0.01, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: -0.06, dy: 0.05)))
            n += 1
        }
        guard reveal(record, "Record") else { return }
        shot("vekturs-before")
        record.tap()
        let recording = any("label CONTAINS[c] %@", "Recording").firstMatch
        let stopRec = app.buttons["Stop recording"]
        XCTAssertTrue(recording.waitForExistence(timeout: 4) || stopRec.exists, "Record did not start recording")
        // move the pad while recording
        let padArea = any("label == %@", "Vector pad").firstMatch
        if padArea.exists {
            let c = padArea.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.2))
            c.press(forDuration: 0.1, thenDragTo: padArea.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.8)))
        }
        shot("vekturs-recording")
        if stopRec.exists { stopRec.tap() }
        let play = app.buttons.matching(NSPredicate(format: "label ==[c] %@", "Play")).firstMatch
        if reveal(play, "Vektur Play") {
            play.tap()
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label ==[c] %@", "Stop")).firstMatch.waitForExistence(timeout: 3),
                          "Play did not start the loop")
        }
        shot("vekturs-after")
    }
}
