import XCTest
@testable import SpotTheAI

private func makeRounds(_ count: Int, categories: [String] = ["a", "b", "c"]) -> [Round] {
    (0..<count).map { n in
        Round(id: String(format: "r-%03d", n), category: categories[n % categories.count],
              hint: LocalizedText(ko: "힌트", en: "hint"),
              images: [
                RoundImage(file: "h\(n)a.jpg", isAI: false),
                RoundImage(file: "h\(n)b.jpg", isAI: false),
                RoundImage(file: "h\(n)c.jpg", isAI: false),
                RoundImage(file: "a\(n).jpg", isAI: true),
              ])
    }
}

final class StageTests: XCTestCase {
    func testDefinitionIsDeterministicAndThemed() {
        let rounds = makeRounds(30)
        let first = StageCatalog.definition(2, rounds: rounds)
        let again = StageCatalog.definition(2, rounds: rounds.reversed())
        XCTAssertEqual(first.rounds.map(\.id), again.rounds.map(\.id))
        XCTAssertEqual(first.questionCount, StageCatalog.questionCount)
        XCTAssertEqual(first.category, "b")
        XCTAssertTrue(first.rounds.allSatisfy { $0.category == "b" })
        XCTAssertEqual(Set(first.rounds.map(\.id)).count, first.questionCount)

        let mixed = StageCatalog.definition(StageCatalog.themedCount + 1, rounds: rounds)
        XCTAssertNil(mixed.category)
        XCTAssertNotEqual(StageCatalog.definition(1, rounds: rounds).rounds.map(\.id),
                          StageCatalog.definition(4, rounds: rounds).rounds.map(\.id))
    }

    func testSmallCategoryIsToppedUp() {
        // Category "z" has two rounds only.
        let rounds = makeRounds(12, categories: ["a"]) + [
            Round(id: "z-1", category: "z", hint: LocalizedText(ko: "", en: ""), images: makeRounds(1)[0].images),
            Round(id: "z-2", category: "z", hint: LocalizedText(ko: "", en: ""), images: makeRounds(1)[0].images),
        ]
        let stage = StageCatalog.definition(2, rounds: rounds)
        XCTAssertEqual(stage.category, "z")
        XCTAssertEqual(stage.questionCount, StageCatalog.questionCount)
        XCTAssertEqual(stage.rounds.filter { $0.category == "z" }.count, 2)
    }

    func testEveryStageOfTheBundledContentIsPlayable() {
        let rounds = ContentStore.shared.rounds
        for stage in 1...StageCatalog.count {
            let definition = StageCatalog.definition(stage, rounds: rounds)
            XCTAssertEqual(definition.questionCount, StageCatalog.questionCount, "stage \(stage)")
            XCTAssertLessThanOrEqual(definition.required, definition.questionCount)
            XCTAssertGreaterThanOrEqual(definition.timeLimit, GameEngine.minTime)
        }
    }

    func testStarsFollowThePassMark() {
        XCTAssertEqual(StageCatalog.stars(stage: 1, correct: 2), 0)
        XCTAssertEqual(StageCatalog.stars(stage: 1, correct: 3), 1)
        XCTAssertEqual(StageCatalog.stars(stage: 1, correct: 4), 2)
        XCTAssertEqual(StageCatalog.stars(stage: 1, correct: 5), 3)
        XCTAssertEqual(StageCatalog.stars(stage: 20, correct: 3), 0)
        XCTAssertEqual(StageCatalog.stars(stage: 20, correct: 4), 2)
        XCTAssertEqual(StageCatalog.stars(stage: 40, correct: 4), 0)
        XCTAssertEqual(StageCatalog.stars(stage: 40, correct: 5), 3)
    }

    func testStageGameHasNoLivesAndAFixedClock() {
        let stage = StageCatalog.definition(12, rounds: makeRounds(30))
        let engine = GameEngine(rounds: stage.rounds, mode: .stage(12), seed: StageCatalog.seed(for: 12),
                                timeLimits: { _ in stage.timeLimit })
        XCTAssertEqual(engine.totalQuestions, 5)
        XCTAssertEqual(engine.timeLimit, stage.timeLimit)
        for _ in 0..<5 {
            XCTAssertEqual(engine.phase, .playing)
            XCTAssertEqual(engine.timeLimit, stage.timeLimit)
            engine.select((engine.question.aiIndex + 1) % 4)
            engine.next()
        }
        XCTAssertEqual(engine.phase, .gameOver)
        XCTAssertEqual(engine.lives, GameEngine.startingLives)
        XCTAssertFalse(engine.canRevive)
        XCTAssertEqual(engine.summary.answered, 5)
        XCTAssertEqual(engine.summary.correct, 0)
    }

    func testHeartsRefillOverTime() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var bank = HeartBank()
        XCTAssertEqual(bank.count(at: start), 5)
        XCTAssertNil(bank.nextHeart(at: start))
        for _ in 0..<5 { XCTAssertTrue(bank.spend(at: start)) }
        XCTAssertFalse(bank.spend(at: start))
        XCTAssertEqual(bank.count(at: start), 0)
        XCTAssertEqual(bank.nextHeart(at: start), HeartBank.interval)

        let later = start.addingTimeInterval(HeartBank.interval * 2 + 60)
        XCTAssertEqual(bank.count(at: later), 2)
        XCTAssertEqual(bank.nextHeart(at: later) ?? 0, HeartBank.interval - 60, accuracy: 0.001)
        XCTAssertTrue(bank.spend(at: later))
        // Spending does not reset the heart that is already refilling.
        XCTAssertEqual(bank.nextHeart(at: later) ?? 0, HeartBank.interval - 60, accuracy: 0.001)
        XCTAssertEqual(bank.count(at: start.addingTimeInterval(HeartBank.interval * 100)), 5)

        // A refund on a full bank is kept as a bonus.
        var full = HeartBank()
        full.add(1, at: start)
        XCTAssertEqual(full.count(at: start), 6)
        XCTAssertTrue(full.spend(at: start))
        XCTAssertNil(full.nextHeart(at: start))

        // Setting the clock back never produces a negative wait.
        XCTAssertEqual(bank.nextHeart(at: start.addingTimeInterval(-500)), HeartBank.interval)
    }
}

@MainActor
final class StageProgressTests: XCTestCase {
    func testStageProgressAndHeartsPersist() {
        let name = "test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = Settings(defaults: defaults)
        let now = Date(timeIntervalSince1970: 2_000_000)

        XCTAssertEqual(settings.unlockedStage, 1)
        XCTAssertFalse(settings.recordStage(1, stars: 0))
        XCTAssertEqual(settings.unlockedStage, 1)
        XCTAssertTrue(settings.recordStage(1, stars: 1))
        XCTAssertEqual(settings.unlockedStage, 2)
        XCTAssertFalse(settings.recordStage(1, stars: 3))
        XCTAssertFalse(settings.recordStage(1, stars: 2))
        XCTAssertEqual(settings.stars(for: 1), 3)
        XCTAssertEqual(settings.stars(for: 9), 0)
        XCTAssertEqual(settings.totalStars, 3)

        XCTAssertTrue(settings.spendHeart(at: now))
        XCTAssertEqual(settings.hearts.count(at: now), 4)
        settings.addHearts(1, at: now)

        let reloaded = Settings(defaults: defaults)
        XCTAssertEqual(reloaded.stars(for: 1), 3)
        XCTAssertEqual(reloaded.unlockedStage, 2)
        XCTAssertEqual(reloaded.hearts.count(at: now), 5)
    }
}

/// Two transports wired back to back, delivering messages immediately.
@MainActor
private final class PipeTransport: VersusTransport {
    var onMessage: ((VersusMessage) -> Void)?
    var onDisconnect: (() -> Void)?
    weak var peer: PipeTransport?
    var dropOutgoing = false
    private(set) var closed = false

    func send(_ message: VersusMessage) {
        guard !closed, !dropOutgoing, let peer, !peer.closed else { return }
        peer.onMessage?(message)
    }

    func close() {
        guard !closed else { return }
        closed = true
        peer?.onDisconnect?()
    }
}

@MainActor
final class VersusTests: XCTestCase {
    private func makePair(count: Int = 20) -> (VersusEngine, VersusEngine, PipeTransport, PipeTransport) {
        let left = PipeTransport()
        let right = PipeTransport()
        left.peer = right
        right.peer = left
        let rounds = makeRounds(count)
        let a = VersusEngine(rounds: rounds, roomCode: 43210, transport: left, nonce: 5)
        let b = VersusEngine(rounds: rounds.reversed(), roomCode: 43210, transport: right, nonce: 99)
        return (a, b, left, right)
    }

    func testBothPlayersGetTheSameQuestions() {
        let (a, b, _, _) = makePair()
        XCTAssertEqual(a.phase, .connecting)
        a.start()
        b.start()
        XCTAssertEqual(a.phase, .playing)
        XCTAssertEqual(b.phase, .playing)
        XCTAssertEqual(a.questions.count, VersusEngine.questionCount)
        XCTAssertEqual(a.questions, b.questions)
    }

    func testHelloIsRepeatedUntilTheOtherSideHears() {
        let (a, b, left, _) = makePair()
        left.dropOutgoing = true
        a.start()
        XCTAssertEqual(b.phase, .connecting)
        left.dropOutgoing = false
        b.start()  // b's hello reaches a, which begins; a's own first hello was lost
        XCTAssertEqual(a.phase, .playing)
        XCTAssertEqual(b.phase, .connecting)
        b.tick(VersusEngine.helloInterval)  // b knocks again, a answers
        XCTAssertEqual(b.phase, .playing)
        XCTAssertEqual(a.questions, b.questions)
    }

    func testFullMatchScoresAndResult() {
        let (a, b, _, _) = makePair()
        a.start()
        b.start()
        for round in 0..<VersusEngine.questionCount {
            XCTAssertEqual(a.index, round)
            XCTAssertEqual(b.index, round)
            let ai = a.questions[round].aiIndex
            let shown = b.theirScore
            a.select(ai)
            XCTAssertEqual(a.phase, .waiting)
            XCTAssertTrue(b.opponentAnswered)
            XCTAssertEqual(b.theirScore, shown, "the other score stays hidden until both answered")
            b.select((ai + 1) % 4)
            XCTAssertEqual(a.phase, .revealed)
            XCTAssertEqual(b.phase, .revealed)
            XCTAssertEqual(a.theirAnswer?.correct, false)
            XCTAssertEqual(b.theirAnswer?.points, 150)
            a.tick(VersusEngine.revealTime)
            b.tick(VersusEngine.revealTime)
        }
        XCTAssertEqual(a.phase, .finished(.won))
        XCTAssertEqual(b.phase, .finished(.lost))
        XCTAssertEqual(a.myScore, 150 * VersusEngine.questionCount)
        XCTAssertEqual(b.theirScore, a.myScore)
        XCTAssertEqual(b.myScore, 0)
        XCTAssertEqual(a.myCorrect, VersusEngine.questionCount)
        XCTAssertEqual(b.theirCorrect, VersusEngine.questionCount)
    }

    func testTimeoutsCountAsMissesAndEndInADraw() {
        let (a, b, _, _) = makePair()
        a.start()
        b.start()
        for _ in 0..<VersusEngine.questionCount {
            a.tick(VersusEngine.timeLimit)
            XCTAssertEqual(a.phase, .waiting)
            b.tick(VersusEngine.timeLimit)
            XCTAssertEqual(a.phase, .revealed)
            a.tick(VersusEngine.revealTime)
            b.tick(VersusEngine.revealTime)
        }
        XCTAssertEqual(a.phase, .finished(.draw))
        XCTAssertEqual(b.phase, .finished(.draw))
    }

    func testFasterAnswerEarnsMore() {
        let (a, b, _, _) = makePair()
        a.start()
        b.start()
        let ai = a.questions[0].aiIndex
        a.tick(VersusEngine.timeLimit / 2)
        b.tick(VersusEngine.timeLimit / 2)
        a.select(ai)
        b.tick(VersusEngine.timeLimit / 4)
        b.select(ai)
        XCTAssertEqual(a.myScore, 125)
        XCTAssertEqual(a.theirScore, 113)
        XCTAssertEqual(b.myScore, 113)
    }

    func testLeavingGivesTheOtherPlayerTheWin() {
        let (a, b, _, _) = makePair()
        a.start()
        b.start()
        a.quit()
        XCTAssertEqual(a.phase, .finished(.lost))
        XCTAssertEqual(b.phase, .finished(.opponentLeft))
    }

    func testSilentOpponentIsCalledAfterThePatienceRunsOut() {
        let (a, b, _, right) = makePair()
        a.start()
        b.start()
        right.dropOutgoing = true
        a.select(a.questions[0].aiIndex)
        a.tick(VersusEngine.patience - 1)
        XCTAssertEqual(a.phase, .waiting)
        a.tick(1)
        XCTAssertEqual(a.phase, .finished(.opponentLeft))
        _ = b
    }

    func testMessagesSurviveJSON() throws {
        for message in [VersusMessage.hello(nonce: .max), .answer(question: 3, correct: true, points: 142)] {
            let data = try JSONEncoder().encode(message)
            XCTAssertEqual(try JSONDecoder().decode(VersusMessage.self, from: data), message)
        }
    }
}
