import GameKit
import Observation
import UIKit

/// Game Center sign-in, score submission and the leaderboard screen.
@MainActor
@Observable
final class GameCenter: NSObject, GKGameCenterControllerDelegate {
    static let shared = GameCenter()

    /// Leaderboard IDs; create the same IDs in App Store Connect.
    /// `daily` should be a recurring leaderboard that resets every day.
    enum Leaderboard {
        static let best = "com.aipicturefind.game.highscore"
        static let daily = "com.aipicturefind.game.daily"
    }

    private(set) var isAuthenticated = false

    func authenticate() {
        GKLocalPlayer.local.authenticateHandler = { [weak self] viewController, _ in
            Task { @MainActor in
                if let viewController {
                    UIApplication.shared.topViewController?.present(viewController, animated: true)
                    return
                }
                guard let self else { return }
                self.isAuthenticated = GKLocalPlayer.local.isAuthenticated
                let best = Settings.shared.bestScore
                if self.isAuthenticated, best > 0 {
                    self.submit(score: best, to: Leaderboard.best)
                }
            }
        }
    }

    func submit(_ summary: GameSummary) {
        guard summary.mode.stageNumber == nil else { return }
        submit(score: summary.score, to: summary.mode.isDaily ? Leaderboard.daily : Leaderboard.best)
    }

    private func submit(score: Int, to leaderboard: String) {
        guard isAuthenticated else { return }
        Task {
            try? await GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local,
                                                 leaderboardIDs: [leaderboard])
        }
    }

    func showLeaderboards() {
        let controller = GKGameCenterViewController(state: .leaderboards)
        controller.gameCenterDelegate = self
        UIApplication.shared.topViewController?.present(controller, animated: true)
    }

    nonisolated func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        Task { @MainActor in
            gameCenterViewController.dismiss(animated: true)
        }
    }
}

extension UIApplication {
    /// The view controller currently on top, for presenting system screens from SwiftUI.
    var topViewController: UIViewController? {
        let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
