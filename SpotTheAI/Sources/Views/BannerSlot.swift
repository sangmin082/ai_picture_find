import GoogleMobileAds
import SwiftUI
import UIKit

/// Banner ad along the bottom of the menu screens. Never shown while a round
/// is being played: fast taps next to an ad cause accidental clicks.
struct BannerSlot: View {
    // Portrait-only iPhone app, so the screen width is the banner width.
    private let size = currentOrientationAnchoredAdaptiveBanner(width: UIScreen.main.bounds.width)

    var body: some View {
        VStack(spacing: 0) {
            Rule()
            // The height is reserved up front so the screen does not jump when the ad arrives.
            BannerHost(size: size)
                .frame(width: size.size.width, height: size.size.height)
        }
        .frame(maxWidth: .infinity)
        .background(Theme.wall)
    }
}

private struct BannerHost: UIViewRepresentable {
    let size: AdSize

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: size)
        banner.adUnitID = AdsManager.UnitID.banner
        banner.rootViewController = UIApplication.shared.topViewController
        banner.load(Request())
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {}
}
