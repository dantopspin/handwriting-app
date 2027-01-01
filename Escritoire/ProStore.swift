import Observation
import StoreKit
import SwiftUI

/// What Pro costs, whether it is on, and buying it. Apple takes the payment; nothing about it is stored elsewhere.
@Observable final class ProStore {
    enum Plan: String, CaseIterable, Identifiable {
        case year, month, good
        var id: String { "pro.\(rawValue)" }
        /// Written on the stamp.
        var stamp: String {
            switch self {
            case .year: String(localized: "1 YEAR")
            case .month: String(localized: "1 MONTH")
            case .good: String(localized: "FOR GOOD")
            }
        }
        var name: String {
            switch self {
            case .year: String(localized: "A year")
            case .month: String(localized: "A month")
            case .good: String(localized: "For good")
            }
        }
    }

    /// The App Store's own prices, in the buyer's currency.
    struct Offer: Equatable {
        var price: String
        /// Paid instead of the price for the first month, by those who can have it.
        var first: String?
        /// How much less a year costs than twelve months, and what those cost.
        var saving: Saving?
    }

    struct Saving: Equatable {
        /// In whole percents, never rounded up.
        var percent: Int
        var month: String
        var twelve: String
    }

    enum Outcome { case bought, waiting, left }

    /// The stamp somebody has. Remembered, so that nothing changes on the page while the App Store is asked.
    private(set) var plan: Plan? {
        didSet { if isReal { UserDefaults.standard.set(plan?.rawValue, forKey: Self.key) } }
    }
    private(set) var offers: [Plan: Offer] = [:]
    private(set) var isLoading = false

    var isPro: Bool { plan != nil }

    private static let key = "proPlan"
    private let isReal: Bool
    private var products: [Plan: Product] = [:]
    private var updates: Task<Void, Never>?

    init() {
        isReal = true
        plan = UserDefaults.standard.string(forKey: Self.key).flatMap(Plan.init)
        // Renewals, refunds, and purchases a parent approved later.
        updates = Task { [weak self] in
            await self?.check()
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.check()
            }
        }
    }

    /// For looking at the screens without the App Store.
    init(offers: [Plan: Offer], plan: Plan? = nil) {
        isReal = false
        self.offers = offers
        self.plan = plan
    }

    /// Asks the App Store which stamp is valid now. Works without a connection too.
    func check() async {
        var found: Set<Plan> = []
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, let plan = Plan.allCases.first(where: { $0.id == transaction.productID }) { found.insert(plan) }
        }
        plan = [Plan.good, .year, .month].first(where: found.contains)
    }

    func loadPrices() async {
        guard isReal, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        guard let found = try? await Product.products(for: Plan.allCases.map(\.id)) else { return }
        var products: [Plan: Product] = [:], offers: [Plan: Offer] = [:]
        for product in found {
            guard let plan = Plan.allCases.first(where: { $0.id == product.id }) else { continue }
            products[plan] = product
            offers[plan] = Offer(price: product.displayPrice)
        }
        if let month = products[.month] {
            if let subscription = month.subscription, let first = subscription.introductoryOffer, first.paymentMode != .freeTrial, await subscription.isEligibleForIntroOffer {
                offers[.month]?.first = first.displayPrice
            }
            if let year = products[.year], let percent = Self.saving(year: year.price, month: month.price) {
                offers[.year]?.saving = Saving(percent: percent, month: month.displayPrice, twelve: (month.price * 12).formatted(month.priceFormatStyle))
            }
        }
        (self.products, self.offers) = (products, offers)
    }

    static func saving(year: Decimal, month: Decimal) -> Int? {
        guard month > 0, year > 0 else { return nil }
        let percent = Int(NSDecimalNumber(decimal: (1 - year / (month * 12)) * 100).doubleValue.rounded(.down))
        return percent > 0 ? percent : nil
    }

    func buy(_ plan: Plan, with purchase: PurchaseAction) async throws -> Outcome {
        guard let product = products[plan] else { throw StoreKitError.unknown }
        switch try await purchase(product) {
        case .success(let result):
            guard case .verified(let transaction) = result else { throw StoreKitError.unknown }
            await transaction.finish()
            await check()
            // The App Store can take a moment to list what was just paid for.
            if self.plan == nil { self.plan = plan }
            return .bought
        case .pending: return .waiting
        case .userCancelled: return .left
        @unknown default: return .left
        }
    }

    /// Finds what was bought on another device. Returns whether Pro is on.
    func restore() async throws -> Bool {
        try await AppStore.sync()
        await check()
        return isPro
    }
}
