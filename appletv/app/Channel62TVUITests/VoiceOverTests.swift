import XCTest

/// Everything with VoiceOver on, and only by what it says. (Xcode 27 can listen to it.)
final class VoiceOverTests: XCTestCase {
    private let app = XCUIApplication(), voice = XCUIDevice.shared.voiceOverService, remote = XCUIRemote.shared
    private var heard: [String] = []

    override func setUp() async throws {
        continueAfterFailure = false
        try await MainActor.run { try voice.enable() }
    }
    override func tearDown() async throws {
        await MainActor.run {
            let all = XCTAttachment(string: heard.joined(separator: "\n"))
            all.name = "what VoiceOver said"
            all.lifetime = .keepAlways
            add(all)
            print("HEARD", heard.joined(separator: "\nHEARD "))
            try? voice.disable()
        }
    }

    private func start(_ arguments: [String]) {
        app.launchArguments = ["-introMute", "YES"] + arguments
        app.launch()
        Thread.sleep(forTimeInterval: 4)
    }
    /// Everything it says within some seconds, one after the other. Xcode cuts each off after 64 letters.
    @discardableResult private func listen(_ note: String, for seconds: Double = 4) -> [String] {
        var said: [String] = []
        let start = Date.now
        while Date.now.timeIntervalSince(start) < seconds {
            if let now = try? voice.currentSpeech().utterance, !now.isEmpty, now != last { last = now; said.append(String(format: "%.1f ", Date.now.timeIntervalSince(start)) + now) }
            Thread.sleep(forTimeInterval: 0.05)
        }
        heard.append("\(note): \(said.joined(separator: " // "))")
        return said
    }
    private var last = ""
    @discardableResult private func press(_ button: XCUIRemote.Button, _ note: String, for seconds: Double = 4) -> [String] { remote.press(button); return listen(note, for: seconds) }

    /// A film is its name, how long it is and at most one more sentence. Then it's quiet.
    func testHomeIsBrief() {
        start([])
        listen("start", for: 7)
        XCTAssertFalse(app.descendants(matching: .any)["The intro is playing. Press any button to skip it."].exists, "the intro started by itself")
        for button in [XCUIRemote.Button.right, .right, .up] {
            let said = press(button, "\(button.rawValue)", for: 13)
            let name = app.buttons.element(matching: NSPredicate(format: "hasFocus == true")).label
            XCTAssertTrue(said.first?.contains(name.prefix(50)) == true, "\(name) wasn't read: \(said)")
            XCTAssertLessThanOrEqual(said.count, 2, "it goes on talking")
            XCTAssertFalse(said.contains { $0.contains(" · ") }, "it reads the details by itself")
        }
        XCTAssertTrue(last.hasPrefix("Turn the dial") || last.hasPrefix("Watch the intro"), last)
    }

    /// Every turn says the station and the film. How it works is said once.
    func testDialSaysWhatsOn() {
        start(["-dialNow", "YES"])
        var all = listen("start", for: 11)
        let half = press(.right, "right", for: 5), station = press(.right, "right", for: 5)
        XCTAssertTrue(half.contains { $0.contains("Two films at once") }, "\(half)")
        XCTAssertTrue(station.contains { $0.contains("Premieres & On Now. ") }, "\(station)")
        all += half + station + press(.left, "left", for: 5)
        XCTAssertEqual(all.filter { $0.contains("Swipe up or down to tune") }.count, 1, "\(all)")
        XCTAssertTrue(press(.down, "down", for: 3).contains { $0.contains("Captions o") }, "\(heard)")
        XCTAssertTrue(press(.down, "down", for: 3).contains { $0.contains("Captions o") }, "\(heard)")
    }
}
