import GameKit

/// Room-code matchmaking on Game Center: players who enter the same code land
/// in the same player group, so they are only matched with each other.
@MainActor
enum VersusMatchmaking {
    static let codeRange = 10_000...99_999

    static func randomCode() -> Int { Int.random(in: codeRange) }

    static func isValid(_ code: Int) -> Bool { codeRange.contains(code) }

    static func playerGroup(for code: Int) -> Int { 7_000_000 + code }

    static func findMatch(code: Int) async throws -> GKMatch {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.playerGroup = playerGroup(for: code)
        let match = try await GKMatchmaker.shared().findMatch(for: request)
        GKMatchmaker.shared().finishMatchmaking(for: match)
        return match
    }

    static func cancel() {
        GKMatchmaker.shared().cancel()
    }
}

/// Carries match messages over a Game Center real-time match.
@MainActor
final class GameKitTransport: NSObject, VersusTransport, GKMatchDelegate {
    var onMessage: ((VersusMessage) -> Void)?
    var onDisconnect: (() -> Void)?
    private let match: GKMatch

    init(match: GKMatch) {
        self.match = match
        super.init()
        match.delegate = self
    }

    func send(_ message: VersusMessage) {
        guard let data = try? JSONEncoder().encode(message) else { return }
        try? match.sendData(toAllPlayers: data, with: .reliable)
    }

    func close() {
        match.delegate = nil
        match.disconnect()
    }

    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        guard let message = try? JSONDecoder().decode(VersusMessage.self, from: data) else { return }
        Task { @MainActor in self.onMessage?(message) }
    }

    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        guard state == .disconnected else { return }
        Task { @MainActor in self.onDisconnect?() }
    }

    nonisolated func match(_ match: GKMatch, didFailWithError error: Error?) {
        Task { @MainActor in self.onDisconnect?() }
    }
}
