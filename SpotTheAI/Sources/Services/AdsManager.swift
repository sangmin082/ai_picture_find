import AppTrackingTransparency
import GoogleMobileAds
import Observation
import UIKit

/// AdMob rewarded (revive), interstitial (every third game) and banner ads.
@MainActor
@Observable
final class AdsManager: NSObject, FullScreenContentDelegate {
    static let shared = AdsManager()

    /// Debug builds use Google's public test units, so development and CI never
    /// count as traffic on the real ones. The app ID is GADApplicationIdentifier in project.yml.
    enum UnitID {
        #if DEBUG
        static let rewarded = "ca-app-pub-3940256099942544/1712485313"
        static let interstitial = "ca-app-pub-3940256099942544/4411468910"
        static let banner = "ca-app-pub-3940256099942544/2435281174"
        #else
        static let rewarded = "ca-app-pub-1063542820867439/2486684531"
        static let interstitial = "ca-app-pub-1063542820867439/5681346593"
        static let banner = "ca-app-pub-1063542820867439/7911410769"
        #endif
    }

    static let interstitialEvery = 3

    private(set) var rewardedReady = false
    /// True once the SDK is running; banners wait for it (and for the tracking prompt).
    private(set) var sdkStarted = false
    @ObservationIgnored private var rewarded: RewardedAd?
    @ObservationIgnored private var interstitial: InterstitialAd?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var earnedReward = false
    @ObservationIgnored private var onDismiss: (() -> Void)?

    /// Asks for tracking permission, then starts the SDK. Call once the app is active.
    func start() async {
        guard !started else { return }
        started = true
        _ = await ATTrackingManager.requestTrackingAuthorization()
        MobileAds.shared.start(completionHandler: { _ in })
        sdkStarted = true
        loadRewarded()
        if !PurchaseManager.shared.adsRemoved { loadInterstitial() }
    }

    private func loadRewarded() {
        Task {
            rewarded = try? await RewardedAd.load(with: UnitID.rewarded, request: Request())
            rewarded?.fullScreenContentDelegate = self
            rewardedReady = rewarded != nil
        }
    }

    private func loadInterstitial() {
        Task {
            interstitial = try? await InterstitialAd.load(with: UnitID.interstitial, request: Request())
            interstitial?.fullScreenContentDelegate = self
        }
    }

    /// Shows the rewarded ad; `completion(true)` when the player earned the reward.
    func showRewarded(completion: @escaping (Bool) -> Void) {
        guard let rewarded, let top = UIApplication.shared.topViewController else {
            completion(false)
            return
        }
        self.rewarded = nil
        rewardedReady = false
        earnedReward = false
        onDismiss = { [weak self] in
            completion(self?.earnedReward ?? false)
            self?.loadRewarded()
        }
        rewarded.present(from: top) { [weak self] in
            self?.earnedReward = true
        }
    }

    /// Shows an interstitial after every third finished classic game.
    func showInterstitialIfDue(gamesPlayed: Int) {
        guard !PurchaseManager.shared.adsRemoved,
              gamesPlayed > 0, gamesPlayed % Self.interstitialEvery == 0,
              let interstitial, let top = UIApplication.shared.topViewController else { return }
        self.interstitial = nil
        onDismiss = { [weak self] in self?.loadInterstitial() }
        interstitial.present(from: top)
    }

    private func finishPresentation() {
        let handler = onDismiss
        onDismiss = nil
        handler?()
    }

    nonisolated func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        Task { @MainActor in self.finishPresentation() }
    }

    nonisolated func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        Task { @MainActor in self.finishPresentation() }
    }
}
