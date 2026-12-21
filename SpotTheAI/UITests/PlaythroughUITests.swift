import XCTest

/// Plays a real game through the UI. CI records the screen during this test,
/// so the pauses are paced for a viewer rather than for speed.
final class PlaythroughUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest", "1", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func score() -> Int {
        Int(element("score").label) ?? -1
    }

    func testPlayThroughAGame() {
        let start = element("start")
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        pause(3.5)  // CI starts recording once the app is up; leave the home screen on view
        start.tap()

        // Three correct answers: the score rises and a combo builds.
        var last = 0
        for round in 1...3 {
            let ai = element("tile-ai")
            XCTAssertTrue(ai.waitForExistence(timeout: 5), "round \(round)")
            pause(1.6)
            ai.tap()
            let next = element("next")
            XCTAssertTrue(next.waitForExistence(timeout: 3))
            XCTAssertGreaterThan(score(), last, "round \(round)")
            last = score()

            if round == 1 {
                // After the reveal a long press shows the painting's details.
                let human = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "identifier BEGINSWITH 'tile-human-'")).firstMatch
                human.press(forDuration: 0.6)
                let info = element("artwork-info")
                XCTAssertTrue(info.waitForExistence(timeout: 3))
                pause(1.5)
                // Tapping the dimmed area above the sheet closes it.
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
                let gone = NSPredicate(format: "exists == false")
                wait(for: [expectation(for: gone, evaluatedWith: info)], timeout: 5)
            }
            pause(1.4)
            next.tap()
        }
        // 150 + 170 + 190 at most; anything above 300 proves combo bonuses applied.
        XCTAssertGreaterThan(last, 300)

        // Three wrong answers end the game.
        for miss in 1...3 {
            let human = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'tile-human-'")).firstMatch
            XCTAssertTrue(human.waitForExistence(timeout: 5), "miss \(miss)")
            pause(1.2)
            human.tap()
            let next = element("next")
            XCTAssertTrue(next.waitForExistence(timeout: 3))
            XCTAssertEqual(score(), last, "a wrong answer must not score")
            pause(1.2)
            next.tap()
        }

        let result = element("result-score")
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(Int(result.label), last)
        pause(2.5)

        // Back home, the best score is the one just made.
        element("home").tap()
        XCTAssertTrue(element("start").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["\(last)"].waitForExistence(timeout: 3))
        pause(1)
    }

    func testTimeoutCostsALife() {
        let start = element("start")
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.tap()
        XCTAssertTrue(element("tile-ai").waitForExistence(timeout: 5))
        // The first question allows 10 seconds; do nothing.
        XCTAssertTrue(element("next").waitForExistence(timeout: 14))
        XCTAssertEqual(score(), 0)
    }

    func testClearAStage() {
        let stages = element("stages")
        XCTAssertTrue(stages.waitForExistence(timeout: 20))
        stages.tap()
        let play = element("stage-play")
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        XCTAssertTrue(element("stage-1").exists)
        play.tap()
        for round in 1...5 {
            let ai = element("tile-ai")
            XCTAssertTrue(ai.waitForExistence(timeout: 5), "round \(round)")
            ai.tap()
            let next = element("next")
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        let result = element("stage-result")
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "통과!")
        // Stage 2 is now open.
        element("stage-list").tap()
        XCTAssertTrue(element("stage-2").waitForExistence(timeout: 5))
        XCTAssertTrue(element("stage-2").isEnabled)
        XCTAssertFalse(element("stage-3").isEnabled)
    }

    func testVersusAgainstTheBot() {
        app.terminate()
        app.launchArguments = ["-uitest", "1", "-screen", "versusgame", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        for round in 1...7 {
            // The same tile stays on screen during the reveal, so wait for the counter to move on.
            let progress = element("versus-progress")
            let onRound = NSPredicate(format: "label == %@", "\(round) / 7")
            let moved = XCTNSPredicateExpectation(predicate: onRound, object: progress)
            XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: 12), .completed, "round \(round)")
            pause(0.4)
            element("tile-ai").tap()
        }
        let result = element("versus-result")
        XCTAssertTrue(result.waitForExistence(timeout: 15))
        XCTAssertEqual(result.label, "승리!")
    }
}
