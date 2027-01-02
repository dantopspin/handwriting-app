import XCTest

/// Taps through the app as a person does. They leave letters behind, so use a simulator without letters of your own.
@MainActor final class ScreenTests: XCTestCase {
    let app = XCUIApplication()

    /// To run them sideways: TEST_RUNNER_SIDEWAYS=1 xcodebuild test …
    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = ProcessInfo.processInfo.environment["SIDEWAYS"] == nil ? .portrait : .landscapeLeft
    }

    private func button(_ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
    private func tap(_ start: String) { let found = button(start); XCTAssert(found.waitForExistence(timeout: 20), "No button “\(start)”"); found.tap() }
    private var page: XCUIElement { app.textViews.firstMatch }

    private func open() {
        app.launch()
        if button("Get started").waitForExistence(timeout: 4) { tap("Get started"); tap("Write something else"); sleep(1); goHome() }
    }
    private func goHome() { for _ in 0..<4 where !button("Settings").waitForExistence(timeout: 2) { app.navigationBars.buttons.firstMatch.tap() } }
    private func begin() {
        if button("Start the letter").waitForExistence(timeout: 2) { tap("Write something else") } else { tap("New letter") }
        // An empty iPad shows the occasions at home, so there it goes straight to the page.
        if button("Blank").waitForExistence(timeout: 3) { tap("Blank") }
        XCTAssert(page.waitForExistence(timeout: 5))
    }
    private func type(_ text: String) {
        app.typeText(text)
        let isThere = expectation(for: NSPredicate(format: "value == %@", text), evaluatedWith: page)
        wait(for: [isThere], timeout: 10)
    }
    private func name() -> String { "Test" + (0..<5).map { _ in String("abcdefghijk".randomElement()!) }.joined() }
    private func finish() { app.navigationBars.buttons["Done"].firstMatch.tap(); XCTAssert(button("Send").waitForExistence(timeout: 20)) }

    func testTypedWordsAreAllThere() {
        open(); begin()
        type("Thank you for the lovely sweater. I wear it every weekend, and it is perfect for our walks by the lake.\n\nWith love,\nSam")
    }

    /// The app is stopped in the middle of typing, as by a crash.
    func testWordsAreKeptWhenTheAppStops() {
        open(); begin()
        let name = name()
        type("Dear \(name),\nHello.")
        sleep(3)
        app.terminate(); open()
        XCTAssert(button(name).waitForExistence(timeout: 5))
    }

    func testAnEmptiedLetterIsNotKept() {
        open(); begin()
        let name = name()
        type("Dear \(name)")
        sleep(3)
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: name.count + 5))
        sleep(2); goHome()
        let count = app.buttons.count
        app.terminate(); open()
        XCTAssertFalse(button(name).exists)
        XCTAssertEqual(app.buttons.count, count)
    }

    func testDeletedLettersComeBack() {
        open(); begin()
        let name = name()
        type("Dear \(name),\nHello."); goHome()
        button(name).press(forDuration: 1.2); tap("Delete")
        XCTAssert(button("Undo").waitForExistence(timeout: 3))
        XCTAssertFalse(button(name).exists)
        tap("Undo")
        XCTAssert(button(name).waitForExistence(timeout: 3))
    }

    func testSendingRightAfterAChange() {
        open(); begin()
        type("Dear \(name()),\nHello."); finish()
        tap("Rewrite")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        tap("Undo"); tap("Send")
        XCTAssert(button("Send to").waitForExistence(timeout: 30))
        tap("Close")
        XCTAssert(button("Send").waitForExistence(timeout: 5))
    }

    /// Said again each time the letter is opened, and before it is sent.
    func testLettersThatAreLeftOut() {
        open(); begin()
        let name = name(), note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Left out'")).firstMatch
        type("Dear \(name),\nHello Ж."); finish(); goHome()
        tap(name)
        XCTAssert(note.waitForExistence(timeout: 10))
        tap("Send")
        XCTAssert(app.staticTexts["Left out: Ж"].waitForExistence(timeout: 10))
    }

    func testAdjusting() {
        open(); begin()
        type("Dear \(name()),\nThank you for the flowers."); finish()
        // An iPad has the panel open beside the page.
        if !button("Adjust").exists { tap("Paper") }
        tap("Adjust")
        XCTAssertFalse(button("Back to normal").exists)
        tap("Close")
        XCTAssert(button("Back to normal").waitForExistence(timeout: 5))
        app.sliders["Slant"].firstMatch.adjust(toNormalizedSliderPosition: 1)
        tap("Back to normal")
        XCTAssert(button("Back to normal").waitForNonExistence(timeout: 5))
    }
}
