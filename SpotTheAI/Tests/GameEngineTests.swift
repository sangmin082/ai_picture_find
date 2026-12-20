import XCTest
@testable import SpotTheAI

final class GameEngineTests: XCTestCase {
    private func makeRounds(_ count: Int) -> [Round] {
        (0..<count).map { n in
            Round(id: String(format: "r-%03d", n), category: "test",
                  hint: LocalizedText(ko: "힌트", en: "hint"),
                  images: [
                    RoundImage(file: "h\(n)a.jpg", isAI: false),
                    RoundImage(file: "h\(n)b.jpg", isAI: false),
                    RoundImage(file: "h\(n)c.jpg", isAI: false),
                    RoundImage(file: "a\(n).jpg", isAI: true),
                  ])
        }
    }

    private func wrongIndex(_ engine: GameEngine) -> Int {
        (engine.question.aiIndex + 1) % 4
    }

    func testCorrectAnswerScoresAndBuildsCombo() {
        let engine = GameEngine(rounds: makeRounds(5), mode: .classic, seed: 1)
        engine.select(engine.question.aiIndex)
        XCTAssertEqual(engine.phase, .revealed(.correct(points: 150)))
        XCTAssertEqual(engine.score, 150)
        XCTAssertEqual(engine.combo, 1)
        engine.next()
        XCTAssertEqual(engine.phase, .playing)
        engine.select(engine.question.aiIndex)
        // 100 base + 50 full time bonus + 20 for the running combo
        XCTAssertEqual(engine.score, 150 + 170)
        XCTAssertEqual(engine.lives, 3)
    }

    func testWrongAnswerCostsLifeAndResetsCombo() {
        let engine = GameEngine(rounds: makeRounds(5), mode: .classic, seed: 2)
        engine.select(engine.question.aiIndex)
        engine.next()
        let pick = wrongIndex(engine)
        engine.select(pick)
        XCTAssertEqual(engine.phase, .revealed(.wrong(selected: pick)))
        XCTAssertEqual(engine.lives, 2)
        XCTAssertEqual(engine.combo, 0)
        XCTAssertEqual(engine.bestCombo, 1)
    }

    func testTimeoutCostsLife() {
        let engine = GameEngine(rounds: makeRounds(5), mode: .classic, seed: 3)
        engine.tick(9.5)
        XCTAssertEqual(engine.phase, .playing)
        engine.tick(1)
        XCTAssertEqual(engine.phase, .revealed(.timeout))
        XCTAssertEqual(engine.lives, 2)
        // Further ticks and taps are ignored until next().
        engine.tick(5)
        engine.select(0)
        XCTAssertEqual(engine.answeredCount, 1)
    }

    func testTimeLimitShrinksToMinimum() {
        XCTAssertEqual(GameEngine.timeLimit(forQuestion: 0), 10, accuracy: 0.001)
        XCTAssertEqual(GameEngine.timeLimit(forQuestion: 5), 8, accuracy: 0.001)
        XCTAssertEqual(GameEngine.timeLimit(forQuestion: 15), 4, accuracy: 0.001)
        XCTAssertEqual(GameEngine.timeLimit(forQuestion: 100), 4, accuracy: 0.001)
    }

    func testGameOverAfterThreeMissesThenReviveOnce() {
        let engine = GameEngine(rounds: makeRounds(5), mode: .classic, seed: 4)
        for _ in 0..<3 {
            engine.select(wrongIndex(engine))
            engine.next()
        }
        XCTAssertEqual(engine.phase, .gameOver)
        XCTAssertTrue(engine.canRevive)
        engine.revive()
        XCTAssertEqual(engine.phase, .playing)
        XCTAssertEqual(engine.lives, 1)
        engine.select(wrongIndex(engine))
        engine.next()
        XCTAssertEqual(engine.phase, .gameOver)
        XCTAssertFalse(engine.canRevive)
        XCTAssertEqual(engine.summary.answered, 4)
    }

    func testClassicReshufflesWhenRoundsRunOut() {
        let engine = GameEngine(rounds: makeRounds(2), mode: .classic, seed: 5)
        for _ in 0..<7 {
            engine.select(engine.question.aiIndex)
            engine.next()
        }
        XCTAssertEqual(engine.phase, .playing)
        XCTAssertEqual(engine.correctCount, 7)
    }

    func testDailyIsDeterministicAndPlaysTenQuestions() {
        let rounds = makeRounds(40)
        let seed = DailyChallenge.seed(for: 20261220)
        let a = GameEngine(rounds: rounds, mode: .daily(dayKey: 20261220), seed: seed)
        let b = GameEngine(rounds: rounds.reversed(), mode: .daily(dayKey: 20261220), seed: seed)
        var played = 0
        while a.phase != .gameOver {
            XCTAssertEqual(a.question, b.question)
            // Always wrong: the daily challenge must not end early.
            a.select(wrongIndex(a)); b.select(wrongIndex(b))
            a.next(); b.next()
            played += 1
            XCTAssertLessThanOrEqual(played, 10)
        }
        XCTAssertEqual(played, 10)
        XCTAssertEqual(a.summary.answered, 10)
        XCTAssertFalse(a.canRevive)
    }

    func testDifferentDaysGiveDifferentRounds() {
        let rounds = makeRounds(40)
        let a = GameEngine(rounds: rounds, mode: .daily(dayKey: 20261220), seed: DailyChallenge.seed(for: 20261220))
        let b = GameEngine(rounds: rounds, mode: .daily(dayKey: 20261221), seed: DailyChallenge.seed(for: 20261221))
        XCTAssertNotEqual(a.question.round.id, b.question.round.id)
    }

    func testDayKey() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))!
        XCTAssertEqual(DailyChallenge.dayKey(for: date, calendar: calendar), 20261220)
    }
}

final class ContentTests: XCTestCase {
    /// Every bundled round has exactly one AI image and all four files exist.
    func testBundledRoundsAreValid() {
        let store = ContentStore.shared
        XCTAssertFalse(store.rounds.isEmpty)
        XCTAssertEqual(Set(store.rounds.map(\.id)).count, store.rounds.count)
        for round in store.rounds {
            XCTAssertEqual(round.images.count, 4, round.id)
            XCTAssertEqual(round.images.filter(\.isAI).count, 1, round.id)
            XCTAssertNotNil(store.categories[round.category], round.id)
            for image in round.images {
                XCTAssertNotNil(store.image(named: image.file), image.file)
            }
        }
    }
}

@MainActor
final class SettingsTests: XCTestCase {
    func testRecordsBestScoreAndDaily() {
        let name = "test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = Settings(defaults: defaults)

        XCTAssertTrue(settings.record(GameSummary(mode: .classic, score: 300, correct: 2, answered: 5, bestCombo: 2)))
        XCTAssertFalse(settings.record(GameSummary(mode: .classic, score: 200, correct: 1, answered: 4, bestCombo: 1)))
        XCTAssertEqual(settings.bestScore, 300)
        XCTAssertEqual(settings.gamesPlayed, 2)

        XCTAssertFalse(settings.hasPlayedDaily(on: 20261220))
        settings.beginDaily(dayKey: 20261220)
        XCTAssertTrue(settings.hasPlayedDaily(on: 20261220))
        XCTAssertFalse(settings.hasPlayedDaily(on: 20261221))
        settings.record(GameSummary(mode: .daily(dayKey: 20261220), score: 900, correct: 7, answered: 10, bestCombo: 4))
        XCTAssertEqual(settings.dailyScore, 900)
        XCTAssertEqual(settings.bestScore, 300)

        // Values persist across instances.
        XCTAssertEqual(Settings(defaults: defaults).bestScore, 300)
    }
}
