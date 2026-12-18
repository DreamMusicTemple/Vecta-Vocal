// Vektur Vocal - interface tests in the iOS Simulator: launch, every page, layer selection, presets menu,
// Settings and About, repeated presentation, rapid tab switching, rotation and relaunch.
// Dream Music Temple
import XCTest

final class VekturVocalUITests: XCTestCase {
    private static let pages = ["LAYERS", "VOICE", "SING", "CHORDS", "VECTORS", "MOD", "STUDIO", "FX"]
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launch()
        // The app shows its pages once the audio engine is running.
        let ready = app.buttons["LAYERS"].waitForExistence(timeout: 45)
        if !ready { shot("launch-failed") }
        XCTAssertTrue(ready, "the main interface did not appear")
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    private var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "\(device)-\(name)"
        a.lifetime = .keepAlways
        add(a)
    }

    private func tab(_ title: String) {
        let button = app.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no \(title) tab")
        button.tap()
    }

    func testEveryPageOpens() {
        shot("01-launch")
        for (i, page) in Self.pages.enumerated() {
            tab(page)
            XCTAssertEqual(app.state, .runningForeground)
            shot(String(format: "02-page-%02d-%@", i, page.lowercased()))
        }
    }

    func testVoiceLayersCanBeSelected() {
        // Regression: the layer buttons were unreachable because panels were placed off their frames.
        tab("VOICE")
        for layer in [2, 3, 4, 1] {
            let button = app.buttons["Vowel pad for layer \(layer)"]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
            XCTAssertTrue(app.staticTexts["Layer \(layer)"].waitForExistence(timeout: 3), "layer \(layer) was not selected")
        }
        shot("03-voice-layer-1")
    }

    func testPresetsMenuOpensAndCloses() {
        let presets = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Presets'")).firstMatch
        XCTAssertTrue(presets.waitForExistence(timeout: 5))
        presets.tap()
        shot("04-presets-open")
        // Close whatever was presented (sheet or menu).
        if app.buttons["Done"].waitForExistence(timeout: 2) { app.buttons["Done"].tap() }
        else if app.buttons["Close"].exists { app.buttons["Close"].tap() }
        else { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(app.buttons["LAYERS"].waitForExistence(timeout: 5))
        // Next / previous preset
        let next = app.buttons["Next preset"]
        if next.exists { for _ in 0..<5 { next.tap() } }
        let previous = app.buttons["Previous preset"]
        if previous.exists { for _ in 0..<5 { previous.tap() } }
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testSettingsAboutAndPrivacy() {
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        shot("05-settings")
        let privacy = app.staticTexts["dreammusictemple.github.io/privacy.html"]
        var swipes = 0
        while !privacy.exists && swipes < 40 { app.swipeUp(); swipes += 1 }
        XCTAssertTrue(privacy.exists, "Privacy Policy link not found in Settings")
        XCTAssertTrue(app.staticTexts["dreammusictemple.github.io/vektur-vocal.html"].exists, "website link not found")
        XCTAssertTrue(app.staticTexts["DMTcymatics@humanoid.net"].exists, "contact email not found")
        XCTAssertTrue(app.staticTexts["Dream Music Temple"].exists)
        app.swipeUp(); app.swipeUp()
        shot("06-about-privacy")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["LAYERS"].waitForExistence(timeout: 5))
    }

    func testSettingsOpensAndClosesRepeatedly() {
        for _ in 0..<12 {
            app.buttons["Settings"].tap()
            XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
            app.buttons["Done"].tap()
            XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        }
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testRapidTabSwitchingAndKeyboardToggle() {
        let start = Date()
        for i in 0..<64 { tab(Self.pages[(i * 3) % Self.pages.count]) }
        let hide = app.buttons["Hide keyboard"]
        if hide.exists {
            hide.tap()
            XCTAssertTrue(app.buttons["Show keyboard"].waitForExistence(timeout: 3))
            app.buttons["Show keyboard"].tap()
        }
        print("UI_STRESS: 64 tab switches in \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
        XCTAssertEqual(app.state, .runningForeground)
        tab("LAYERS")
        shot("07-after-stress")
    }

    func testRotation() {
        for (name, orientation) in [("landscape", UIDeviceOrientation.landscapeLeft), ("portrait", .portrait)] {
            XCUIDevice.shared.orientation = orientation
            sleep(1)
            XCTAssertEqual(app.state, .runningForeground)
            tab("LAYERS")
            shot("08-\(name)")
        }
    }

    func testBackgroundAndReturn() {
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.buttons["LAYERS"].waitForExistence(timeout: 15), "did not return from the background")
        tab("STUDIO")
        shot("09-after-background")
    }

    func testLaunchPerformance() {
        // Five cold launches; also the repeated launch and termination test.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
