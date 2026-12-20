import SwiftUI

enum Screen: Hashable {
    case home
    case game(GameMode, id: UUID)
    case result(GameSummary, newBest: Bool)
}

struct RootView: View {
    @State private var screen: Screen = .home
    @State private var settings = Settings.shared

    var body: some View {
        ZStack {
            Theme.wall.ignoresSafeArea()
            switch screen {
            case .home:
                HomeView(start: start)
                    .transition(.opacity)
            case .game(let mode, let id):
                GameView(mode: mode, onFinish: finish, onQuit: { screen = .home })
                    .id(id)
                    .transition(.opacity)
            case .result(let summary, let newBest):
                ResultView(summary: summary, newBest: newBest,
                           playAgain: { start(.classic) },
                           goHome: { screen = .home })
                    .transition(.opacity)
            }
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

    private func finish(_ summary: GameSummary) {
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
        case "result":
            let sample = GameSummary(mode: .classic, score: 2480, correct: 17, answered: 20, bestCombo: 9)
            screen = .result(sample, newBest: true)
        default:
            break
        }
    }
}
