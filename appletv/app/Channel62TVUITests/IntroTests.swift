import XCTest

/// Presses real buttons on the simulated remote.
final class IntroTests: XCTestCase {
    private let app = XCUIApplication()
    private var replay: XCUIElement { app.buttons["Watch the intro"] }
    private var skipHint: XCUIElement { app.staticTexts["Press any button to skip"] }

    override func setUp() { continueAfterFailure = false }

    private func startIntro(_ extra: [String] = []) {
        app.launchArguments = ["-introMute", "YES", "-introOffline", "YES"] + extra
        app.launch()
        XCTAssertTrue(skipHint.waitForExistence(timeout: 10), "the intro didn't start")
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func skips(with button: XCUIRemote.Button, _ name: String) {
        startIntro()
        XCUIRemote.shared.press(button)
        XCTAssertTrue(skipHint.waitForNonExistence(timeout: 3), "\(name) didn't skip")
        XCTAssertEqual(app.state, .runningForeground, "\(name) left the app")
        XCTAssertTrue(replay.exists && replay.isEnabled, "Home isn't ready after \(name)")
        let first = app.buttons.element(boundBy: 2)
        XCTAssertTrue(first.label.hasPrefix("Channel Sixty-Two (We Like You!)"), "first is \(first.label)")
        XCTAssertTrue(first.wait(for: \.hasFocus, toEqual: true, timeout: 3), "We Like You! isn't selected after \(name)")
    }

    func testSelectSkips() { skips(with: .select, "Select") }
    func testBackSkips() { skips(with: .menu, "Back") }
    func testPlayPauseSkips() { skips(with: .playPause, "Play/Pause") }
    func testArrowSkips() { skips(with: .down, "Down") }

    /// A press while the show is still getting ready. It must not start behind Home later.
    func testSkipsAtOnce() {
        app.launchArguments = ["-introMute", "YES", "-introOffline", "YES", "-introLog", "YES"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        for _ in 0..<6 where !(replay.exists && replay.isEnabled) { XCUIRemote.shared.press(.playPause) }
        XCTAssertTrue(replay.waitForExistence(timeout: 5) && replay.isEnabled, "Home isn't ready")
        Thread.sleep(forTimeInterval: 6)
        XCTAssertFalse(skipHint.exists, "the show came back")
        XCTAssertTrue(replay.isEnabled, "the show came back behind Home")
    }

    /// Skip, then play it again from Home, then skip again.
    func testWatchAgain() {
        startIntro()
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(skipHint.waitForNonExistence(timeout: 3))
        reach(replay)
        XCTAssertTrue(replay.hasFocus, "can't reach the button")
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(skipHint.waitForExistence(timeout: 10), "it didn't play again")
        Thread.sleep(forTimeInterval: 1.5)
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(skipHint.waitForNonExistence(timeout: 3))
    }

    private func keep(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    /// Up to the two buttons above the films, then left or right to the one that's wanted.
    private func reach(_ button: XCUIElement) {
        for _ in 0..<6 where !replay.hasFocus && !app.buttons["Turn the dial"].hasFocus { XCUIRemote.shared.press(.up) }
        for way in [XCUIRemote.Button.right, .left] where !button.hasFocus { XCUIRemote.shared.press(way) }
    }

    private var dial: XCUIElement { app.descendants(matching: .any)["dial"].firstMatch }
    private func dialSays(_ start: String, _ message: String) {
        let says = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", start), object: dial)
        XCTAssertEqual(XCTWaiter.wait(for: [says], timeout: 5), .completed, "\(message): \(dial.value ?? "nothing")")
    }

    /// The dial opens on our song. The arrows walk from stop to stop, a click opens the film, Back goes back.
    func testDial() {
        app.launchArguments = ["-introSkip", "YES"]
        app.launch()
        let button = app.buttons["Turn the dial"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        reach(button)
        XCTAssertTrue(button.hasFocus, "can't reach the button")
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(dial.waitForExistence(timeout: 5), "the dial didn't open")
        dialSays("62.50 megahertz. We Like You!", "it doesn't start on our song")
        XCUIRemote.shared.press(.right)
        dialSays("62.55 megahertz. Two films at once", "no half after one press")
        XCUIRemote.shared.press(.right)
        dialSays("62.60 megahertz.", "no station after two presses")
        keep("home-dial")
        XCUIRemote.shared.press(.left)
        XCUIRemote.shared.press(.left)
        dialSays("62.50 megahertz. We Like You!", "two presses back")
        XCUIRemote.shared.press(.select)
        let player = app.descendants(matching: .any)["player"].firstMatch
        XCTAssertTrue(player.waitForExistence(timeout: 10), "the film didn't open")
        Thread.sleep(forTimeInterval: 8)      // the player's controls are gone by then; before that, Back only hides them
        keep("joined-film")
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(player.waitForNonExistence(timeout: 10), "Back didn't close the film")
        dialSays("62.50 megahertz. We Like You!", "the dial is gone after the film")
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(button.waitForExistence(timeout: 5) && button.isHittable, "Back didn't return to Home")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// All the way to both ends, quickly, without internet.
    func testDialOffline() {
        app.launchArguments = ["-introSkip", "YES", "-dialNow", "YES", "-introOffline", "YES"]
        app.launch()
        XCTAssertTrue(dial.waitForExistence(timeout: 10), "the dial didn't open")
        XCUIRemote.shared.press(.right, forDuration: 3)
        dialSays("63.00 megahertz.", "holding Right doesn't reach the end")
        for _ in 0..<22 { XCUIRemote.shared.press(.left) }
        dialSays("62.00 megahertz.", "the left end")
        XCUIRemote.shared.press(.select)
        Thread.sleep(forTimeInterval: 2)
        XCUIRemote.shared.press(.menu)
        dialSays("62.00 megahertz.", "back from a film that can't load")
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(replay.waitForExistence(timeout: 5), "Back didn't return to Home")
    }

    /// Home opens a film from the feed and Back returns.
    func testHomePlaysAFilm() {
        app.launchArguments = ["-introSkip", "YES"]
        app.launch()
        XCTAssertTrue(replay.waitForExistence(timeout: 10))
        // The station's own music video is always the first film, and it's selected at the start.
        let first = app.buttons.element(boundBy: 2)
        XCTAssertTrue(first.label.hasPrefix("Channel Sixty-Two (We Like You!)"), "first is \(first.label)")
        XCTAssertTrue(first.wait(for: \.hasFocus, toEqual: true, timeout: 3), "it isn't selected")
        XCUIRemote.shared.press(.select)
        let player = app.descendants(matching: .any)["player"].firstMatch
        XCTAssertTrue(player.waitForExistence(timeout: 10), "the player didn't open")
        Thread.sleep(forTimeInterval: 8)
        keep("film")
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(player.waitForNonExistence(timeout: 10), "Back didn't return to Home")
        XCTAssertEqual(app.state, .runningForeground)
    }
}
