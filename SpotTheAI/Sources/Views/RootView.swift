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
            Theme.background.ignoresSafeArea()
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
        screen = .result(summary, newBest: newBest)
    }

    /// `-screen game|result` launch argument, used for App Store screenshots.
    private func applyDebugScreen() {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "screen") {
        case "game", "reveal":
            screen = .game(.classic, id: UUID())
        case "result":
            let sample = GameSummary(mode: .classic, score: 2480, correct: 17, answered: 20, bestCombo: 9)
            screen = .result(sample, newBest: true)
        default:
            break
        }
        #endif
    }
}
