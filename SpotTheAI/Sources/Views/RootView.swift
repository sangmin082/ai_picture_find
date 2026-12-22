import SwiftUI

enum Screen: Hashable {
    case home
    case game(GameMode, id: UUID)
    case result(GameSummary, newBest: Bool)
    case stages(selected: Int?)
    case stagesDemo
    case stageResult(GameSummary, stage: Int, stars: Int, firstClear: Bool)
    case versus(demo: Bool)
}

struct RootView: View {
    /// Progress shown by the map's screenshot states.
    private static let demoStars: [String: [Int]] = [
        "stagesfloor": Array(repeating: 3, count: 10),
        "stagestop": Array(repeating: 3, count: 33),
        "stagesroof": Array(repeating: 3, count: StageCatalog.count),
    ]

    @State private var screen: Screen = .home

    /// Banner on the menu screens only, and never for players who bought Remove Ads.
    private var showsBanner: Bool {
        guard AdsManager.shared.sdkStarted, !PurchaseManager.shared.adsRemoved else { return false }
        switch screen {
        case .home, .stages, .result, .stageResult: return true
        default: return false
        }
    }
    @State private var settings = Settings.shared

    var body: some View {
        ZStack {
            Theme.wall.ignoresSafeArea()
            switch screen {
            case .home:
                HomeView(start: start,
                         showStages: { screen = .stages(selected: nil) },
                         showVersus: { screen = .versus(demo: false) })
                    .transition(.opacity)
            case .game(let mode, let id):
                GameView(mode: mode, onFinish: finish, onQuit: {
                    if let stage = mode.stageNumber {
                        screen = .stages(selected: stage)
                    } else {
                        screen = .home
                    }
                })
                    .id(id)
                    .transition(.opacity)
            case .result(let summary, let newBest):
                ResultView(summary: summary, newBest: newBest,
                           playAgain: { start(.classic) },
                           goHome: { screen = .home })
                    .transition(.opacity)
            case .stages(let selected):
                StageMapView(initial: selected, play: playStage, goHome: { screen = .home })
                    .transition(.opacity)
            case .stagesDemo:
                StageMapView(demoStars: Self.demoStars[DebugOptions.screen ?? ""] ?? [3, 3, 2, 3, 1, 3, 2, 3, 3, 2, 3, 1, 2],
                             play: { _ in }, goHome: { screen = .home })
            case .stageResult(let summary, let stage, let stars, let firstClear):
                StageResultView(summary: summary, stage: stage, stars: stars, firstClear: firstClear,
                                playStage: playStage,
                                showStages: { screen = .stages(selected: stage) })
                    .transition(.opacity)
            case .versus(let demo):
                VersusView(demo: demo, goHome: { screen = .home })
                    .transition(.opacity)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsBanner { BannerSlot() }
        }
        .animation(.easeInOut(duration: 0.25), value: screen)
        .onAppear(perform: applyDebugScreen)
        .task {
            // No sign-in sheet over screenshots.
            guard DebugOptions.screen == nil, !DebugOptions.uiTest else { return }
            GameCenter.shared.authenticate()
            // The tracking prompt needs an active app; give the first screen a moment.
            try? await Task.sleep(for: .seconds(1))
            await AdsManager.shared.start()
        }
    }

    private func start(_ mode: GameMode) {
        guard !ContentStore.shared.rounds.isEmpty else { return }
        if case .daily(let dayKey) = mode {
            guard !settings.hasPlayedDaily(on: dayKey) else { return }
            settings.beginDaily(dayKey: dayKey)
        }
        screen = .game(mode, id: UUID())
    }

    /// Starts a stage if it is unlocked and a heart is available; otherwise shows the stage list.
    private func playStage(_ stage: Int) {
        guard !ContentStore.shared.rounds.isEmpty else { return }
        let unlimited = PurchaseManager.shared.adsRemoved
        guard stage <= settings.unlockedStage, unlimited || settings.spendHeart() else {
            screen = .stages(selected: min(stage, settings.unlockedStage))
            return
        }
        screen = .game(.stage(stage), id: UUID())
    }

    private func finish(_ summary: GameSummary) {
        if let stage = summary.mode.stageNumber {
            let stars = StageCatalog.stars(stage: stage, correct: summary.correct, total: summary.answered)
            // A cleared stage gives the heart back.
            if stars > 0, !PurchaseManager.shared.adsRemoved { settings.addHearts(1) }
            let firstClear = settings.recordStage(stage, stars: stars)
            settings.record(summary)
            screen = .stageResult(summary, stage: stage, stars: stars, firstClear: firstClear)
            AdsManager.shared.showInterstitialIfDue(gamesPlayed: settings.gamesPlayed)
            return
        }
        let newBest = settings.record(summary)
        GameCenter.shared.submit(summary)
        screen = .result(summary, newBest: newBest)
        if !summary.mode.isDaily {
            AdsManager.shared.showInterstitialIfDue(gamesPlayed: settings.gamesPlayed)
        }
    }

    private func applyDebugScreen() {
        switch DebugOptions.screen {
        case "game", "reveal":
            screen = .game(.classic, id: UUID())
        case "stages":
            screen = .stages(selected: nil)
        case "stagesdemo", "stagestop", "stagesfloor", "stagesroof":
            screen = .stagesDemo
        case "stageresult":
            let sample = GameSummary(mode: .stage(7), score: 612, correct: 4, answered: 5, bestCombo: 3)
            screen = .stageResult(sample, stage: 7, stars: 2, firstClear: true)
        case "versus":
            screen = .versus(demo: false)
        case "versusgame":
            screen = .versus(demo: true)
        case "result":
            let sample = GameSummary(mode: .classic, score: 2480, correct: 17, answered: 20, bestCombo: 9)
            screen = .result(sample, newBest: true)
        default:
            break
        }
    }
}
