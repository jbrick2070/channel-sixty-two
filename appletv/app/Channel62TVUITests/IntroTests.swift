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
        let first = app.buttons.element(boundBy: 1)
        XCTAssertTrue(first.label.hasPrefix("Channel Sixty-Two (We Like You!)"), "first is \(first.label)")
        XCTAssertTrue(first.wait(for: \.hasFocus, toEqual: true, timeout: 3), "We Like You! isn't selected after \(name)")
    }

    func testSelectSkips() { skips(with: .select, "Select") }
    func testBackSkips() { skips(with: .menu, "Back") }
    func testPlayPauseSkips() { skips(with: .playPause, "Play/Pause") }
    func testArrowSkips() { skips(with: .down, "Down") }

    /// Skip, then play it again from Home, then skip again.
    func testWatchAgain() {
        startIntro()
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(skipHint.waitForNonExistence(timeout: 3))
        for _ in 0..<4 where !replay.hasFocus { XCUIRemote.shared.press(.up); XCUIRemote.shared.press(.right) }
        XCTAssertTrue(replay.hasFocus, "can't reach the button")
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(skipHint.waitForExistence(timeout: 10), "it didn't play again")
        Thread.sleep(forTimeInterval: 1.5)
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(skipHint.waitForNonExistence(timeout: 3))
    }

    /// Home opens a film from the feed and Back returns.
    func testHomePlaysAFilm() {
        app.launchArguments = ["-introSkip", "YES"]
        app.launch()
        XCTAssertTrue(replay.waitForExistence(timeout: 10))
        // The station's own music video is always the first film, and it's selected at the start.
        let first = app.buttons.element(boundBy: 1)
        XCTAssertTrue(first.label.hasPrefix("Channel Sixty-Two (We Like You!)"), "first is \(first.label)")
        XCTAssertTrue(first.wait(for: \.hasFocus, toEqual: true, timeout: 3), "it isn't selected")
        XCUIRemote.shared.press(.select)
        let player = app.descendants(matching: .any)["player"].firstMatch
        XCTAssertTrue(player.waitForExistence(timeout: 10), "the player didn't open")
        Thread.sleep(forTimeInterval: 8)
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "film"
        picture.lifetime = .keepAlways
        add(picture)
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(player.waitForNonExistence(timeout: 10), "Back didn't return to Home")
        XCTAssertEqual(app.state, .runningForeground)
    }
}
