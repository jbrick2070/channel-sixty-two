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
    /// Its name has the number, its value the station and the film.
    private func dialSays(_ number: String, _ message: String, starting start: String = "") {
        // BEGINSWITH is false for an empty text.
        let wanted = start.isEmpty ? NSPredicate(format: "label ENDSWITH %@", " " + number) : NSPredicate(format: "label ENDSWITH %@ AND value BEGINSWITH %@", " " + number, start)
        let says = XCTNSPredicateExpectation(predicate: wanted, object: dial)
        XCTAssertEqual(XCTWaiter.wait(for: [says], timeout: 5), .completed, "\(message): \(dial.label), \(dial.value ?? "nothing")")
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
        dialSays("62.50", "it doesn't start on our song", starting: "We Like You!")
        XCUIRemote.shared.press(.right)
        dialSays("62.55", "no half after one press", starting: "Two films at once")
        XCUIRemote.shared.press(.right)
        dialSays("62.60", "no station after two presses")
        keep("home-dial")
        XCUIRemote.shared.press(.left)
        XCUIRemote.shared.press(.left)
        dialSays("62.50", "two presses back", starting: "We Like You!")
        XCUIRemote.shared.press(.select)
        let player = app.descendants(matching: .any)["player"].firstMatch
        XCTAssertTrue(player.waitForExistence(timeout: 10), "the film didn't open")
        Thread.sleep(forTimeInterval: 8)      // the player's controls are gone by then; before that, Back only hides them
        keep("joined-film")
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(player.waitForNonExistence(timeout: 10), "Back didn't close the film")
        dialSays("62.50", "the dial is gone after the film", starting: "We Like You!")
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
        dialSays("63.00", "holding Right doesn't reach the end")
        for _ in 0..<22 { XCUIRemote.shared.press(.left) }
        dialSays("62.00", "the left end")
        XCUIRemote.shared.press(.select)
        Thread.sleep(forTimeInterval: 2)
        XCUIRemote.shared.press(.menu)
        dialSays("62.00", "back from a film that can't load")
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

    // MARK: Accessibility and languages

    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    /// Apple's own check of everything on the screen: names, contrast, cut-off text, text that doesn't grow.
    private func audit(_ place: String, _ arguments: [String], open: (() -> Void)? = nil) throws {
        app.launchArguments = ["-introSkip", "YES"] + arguments
        app.launch()
        open?()
        Thread.sleep(forTimeInterval: 4)
        keep(place)
        var found: [String] = []
        try app.performAccessibilityAudit { issue in
            // On tvOS this check also sees what's hidden from VoiceOver, such as the decoration behind the titles.
            if issue.auditType == .sufficientElementDescription, issue.element?.identifier == "big picture" { return true }
            found.append("\(issue.auditType.rawValue) \(issue.compactDescription) | \(issue.element?.label ?? "?") | \(issue.element.map { "\($0.frame)" } ?? "")")
            return true      // collected, so that all of them are in the report
        }
        XCTAssertEqual(found, [], place)
    }
    func testAuditHome() throws { try audit("home", []) }
    func testAuditHomeLargeText() throws { try audit("home-large", Self.largest) }
    func testAuditDial() throws { try audit("dial", ["-dialNow", "YES"]) }
    func testAuditDialLargeText() throws { try audit("dial-large", ["-dialNow", "YES"] + Self.largest) }

    /// The intro has a name for VoiceOver, and Home behind it doesn't get in the way.
    func testIntroIsNamed() {
        startIntro()
        XCTAssertTrue(app.descendants(matching: .any)["The intro is playing. Press any button to skip it."].exists)
        XCTAssertFalse(replay.exists, "Home can be reached behind the intro")
        keep("intro")
    }

    /// Home and the dial in every language, as pictures to look at too.
    func testLanguagesHome() { eachLanguage("home", []) { code, button, _ in
        XCTAssertEqual(app.buttons.element(boundBy: 0).label, button, code)
        let row = ["es": "Estrenos y ahora al aire", "fr": "Avant-premières et à l’antenne", "de": "Premieren & Jetzt auf Sendung", "it": "Anteprime e in onda ora",
                   "pt-BR": "Estreias e no ar agora", "pl": "Premiery i teraz na antenie", "ja": "プレミア＆放送中", "zh-Hans": "首映与正在播出"][code]!
        XCTAssertTrue(app.staticTexts[row].exists, "\(code): the first row isn't called \(row)")      // from the feed's own list of words
    } }
    func testLanguagesDial() { eachLanguage("dial", ["-dialNow", "YES", "-dialCaptions", "YES"]) { code, _, name in XCTAssertTrue(dial.label.hasPrefix(name + " 62"), "\(code): \(dial.label)") } }

    private func eachLanguage(_ page: String, _ arguments: [String], check: (String, String, String) -> Void) {
        for (code, button, name) in [("es", "Ver la intro", "Dial"), ("fr", "Regarder l’intro", "Cadran"), ("de", "Intro ansehen", "Senderskala"), ("it", "Guarda l’intro", "Manopola di sintonia"),
                                     ("pt-BR", "Assistir à abertura", "Dial"), ("pl", "Obejrzyj czołówkę", "Gałka strojenia"), ("ja", "イントロを見る", "ダイヤル"), ("zh-Hans", "观看片头", "调频旋钮")] {
            app.launchArguments = ["-introSkip", "YES", "-AppleLanguages", "(\(code))", "-AppleLocale", code.replacingOccurrences(of: "-", with: "_")] + arguments
            app.launch()
            XCTAssertTrue((page == "dial" ? dial : app.buttons.element(boundBy: 0)).waitForExistence(timeout: 10), code)
            check(code, button, name)
            if page == "dial" { XCUIRemote.shared.press(.up) }      // the scale stays for five seconds
            Thread.sleep(forTimeInterval: 1.5)
            keep("\(page)-\(code)")
        }
    }
}
