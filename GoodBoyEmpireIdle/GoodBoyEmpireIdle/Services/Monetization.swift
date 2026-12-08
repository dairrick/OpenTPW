import Foundation
import StoreKit

// ─────────────────────────────────────────────────────────────────────────────
//  MONETIZATION SEAMS
//
//  The game only talks to these two protocols. Which implementation is used is
//  decided in `MonetizationFactory`:
//
//   DEBUG builds    → MockRewardedAds + MockPurchases (clearly labelled
//                     "DEV MOCK" in the UI). Nothing is charged, no ad network.
//   RELEASE builds  → UnavailableRewardedAds (no ad SDK is integrated yet, ad
//                     rewards are hidden/disabled) + StoreKitPurchases (real
//                     StoreKit 2; works with Xcode's StoreKit Testing file
//                     `GoodBoyEmpireIdle.storekit` or App Store sandbox once the
//                     products exist in App Store Connect).
//
//  To integrate a real ad network later, implement RewardedAdProvider with the
//  SDK and return it from the factory. No game code changes.
// ─────────────────────────────────────────────────────────────────────────────

protocol RewardedAdProvider: AnyObject {
    /// True only for a real, production ad integration.
    var isLive: Bool { get }
    /// False when ads can't be shown at all (UI hides ad-based rewards).
    var isAvailable: Bool { get }
    var label: String { get }
    /// Shows a rewarded ad. Returns true only if the reward was earned.
    @MainActor func showRewardedAd(placement: String) async -> Bool
}

enum PurchaseOutcome: Equatable {
    case purchased
    case cancelled
    case pending
    case failed(String)
}

protocol PurchaseProvider: AnyObject {
    var isLive: Bool { get }
    var label: String { get }
    @MainActor func purchase(productID: String) async -> PurchaseOutcome
    /// Product ids of non-consumables the player owns (for Restore Purchases).
    @MainActor func restore() async -> [String]
}

// MARK: - Development mocks (never shipped as "live")

final class MockRewardedAds: RewardedAdProvider {
    let isLive = false
    let isAvailable = true
    let label = "DEV MOCK"
    /// Seconds the fake "ad" overlay stays up.
    var simulatedDuration: Double = 1.5

    @MainActor func showRewardedAd(placement: String) async -> Bool {
        try? await Task.sleep(nanoseconds: UInt64(simulatedDuration * 1_000_000_000))
        return true
    }
}

final class MockPurchases: PurchaseProvider {
    let isLive = false
    let label = "DEV MOCK"

    @MainActor func purchase(productID: String) async -> PurchaseOutcome {
        try? await Task.sleep(nanoseconds: 600_000_000)
        return .purchased
    }

    @MainActor func restore() async -> [String] { [] }
}

/// Used in Release until an ad SDK is integrated: ad rewards are unavailable.
final class UnavailableRewardedAds: RewardedAdProvider {
    let isLive = false
    let isAvailable = false
    let label = "Ads not configured"
    @MainActor func showRewardedAd(placement: String) async -> Bool { false }
}

// MARK: - StoreKit 2

final class StoreKitPurchases: PurchaseProvider {
    let isLive = true
    let label = "App Store"
    private var products: [String: Product] = [:]

    @MainActor func purchase(productID: String) async -> PurchaseOutcome {
        do {
            if products[productID] == nil {
                for p in try await Product.products(for: [productID]) { products[p.id] = p }
            }
            guard let product = products[productID] else { return .failed("Product not found: \(productID)") }
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification else { return .failed("Unverified transaction") }
                await transaction.finish()
                return .purchased
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed("Unknown result")
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    @MainActor func restore() async -> [String] {
        var owned: [String] = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result { owned.append(t.productID) }
        }
        return owned
    }
}

enum MonetizationFactory {
    static func makeAds() -> RewardedAdProvider {
        #if DEBUG
        return MockRewardedAds()
        #else
        return UnavailableRewardedAds()
        #endif
    }

    static func makePurchases() -> PurchaseProvider {
        #if DEBUG
        // Set USE_STOREKIT=1 in the scheme's environment to exercise StoreKit
        // Testing with GoodBoyEmpireIdle.storekit instead of the mock.
        if ProcessInfo.processInfo.environment["USE_STOREKIT"] == "1" { return StoreKitPurchases() }
        return MockPurchases()
        #else
        return StoreKitPurchases()
        #endif
    }
}
