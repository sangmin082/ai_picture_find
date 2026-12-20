import Observation
import StoreKit

/// "Remove Ads" non-consumable purchase (StoreKit 2).
@MainActor
@Observable
final class PurchaseManager {
    static let shared = PurchaseManager()

    /// Create a non-consumable product with this ID in App Store Connect.
    static let removeAdsID = "com.aipicturefind.game.removeads"
    private static let cacheKey = "adsRemoved"

    private(set) var adsRemoved: Bool
    private(set) var product: Product?
    private(set) var isWorking = false
    var errorMessage: String?

    @ObservationIgnored private var updates: Task<Void, Never>?

    private init() {
        // Cached so the first screen is right before StoreKit answers.
        adsRemoved = UserDefaults.standard.bool(forKey: Self.cacheKey)
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refresh()
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        if product == nil {
            product = try? await Product.products(for: [Self.removeAdsID]).first
        }
        var owned = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.productID == Self.removeAdsID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        adsRemoved = owned
        UserDefaults.standard.set(owned, forKey: Self.cacheKey)
    }

    func purchase() async {
        guard let product, !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let result = try await product.purchase()
            if case .success(let verification) = result, case .verified(let transaction) = verification {
                await transaction.finish()
                await refresh()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restore() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await AppStore.sync()
        } catch {
            errorMessage = error.localizedDescription
        }
        await refresh()
    }
}
