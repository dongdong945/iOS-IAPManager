//
//  IAPManager+Adapt.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/8.
//
import Foundation
import Adpt
import Adapty

extension AdaptyManager.NotiType: IAPNotification {}

extension AdaptyManager: IAPManagerInterface {
    
    public static var instance: IAPManagerInterface {
        return shared
    }
    
    public var iapUserProfile: IAPProfile? {
        guard let profile = AdaptyManager.shared.profile else { return nil }
        return AdaptyIapProfile(profile: profile)
    }
    
    public func login(uid: String, completion: ((Bool) -> Void)?) {
        
    }
    
    public func logout(completion: ((Bool) -> Void)?) {
        
    }
    
    public var iapNotificationType: any IAPNotification.Type {
        return NotiType.self
    }
    
    public func iapInitialize(configParams: any IAPConfiguration, completion: (((any Error)?) -> Void)?) {
        
    }
    
    public func purchase(productID: String, buyHandle: IAPPurchaseBlock?) {
        
    }
    
    public func purchase(product: any IAPProduct, buyHandle: IAPPurchaseBlock?) {
        
    }
    
    public func restore(handle: IAPPurchaseBlock?) {
        
    }
    
    public func getProducts(offerOrPaywall: String) -> [any IAPProduct] {
        return []
    }
    
    public func getProducts(placementID: String) -> [any IAPProduct] {
        return []
    }
    
    public func getProduct(productID: String) -> (any IAPProduct)? {
        return nil
    }
    
    
}

extension IAPManager {
    public func logShow(placementId: String, local: String = Locale.current.identifier) async {
        await AdaptyManager.shared.logShow(placementId: placementId, local: local)
    }
    
    public func updateProfile(amplitudeDeviceId: String?) {
        AdaptyManager.shared.updateAdaptyProfile(amplitudeDeviceId: amplitudeDeviceId)
    }
    public func updateProfile(mixpanelUserId: String?) {
        AdaptyManager.shared.updateAdaptyProfile(mixpanelUserId: mixpanelUserId)
    }
    public func updateProfile(oneSignalSubscriptionId: String?) {
        AdaptyManager.shared.updateAdaptyProfile(oneSignalSubscriptionId: oneSignalSubscriptionId)
    }
    public func updateProfile(customProperty: String, key: String) throws {
        try AdaptyManager.shared.updateAdaptyProfile(customProperty: customProperty, key: key)
    }
}

extension IAPManager {
    
    public struct AdaptyRemoteConfig: Codable {
        let paywallDesigns: [PaywallDesigns]?
        enum CodingKeys: String, CodingKey {
            case paywallDesigns = "paywall_designs"
        }
    }
    
    public struct PaywallDesigns: Codable {
        public let design: String?
        public let products: [String]?
        public let title: String?
        public let subTitle: String?
        public let button: String?
        enum CodingKeys: String, CodingKey {
            case products = "proucts"        // JSON中单词写错了。只能在这儿做兼容。。
            case design = "design"
            case title = "title"
            case subTitle = "sub-title"
            case button = "button"
        }
        
        public init?(dict: [String: Any]) {
            self.design = dict["design"] as? String
            self.products = dict["products"] as? [String]
            self.title = dict["title"] as? String
            self.subTitle = dict["sub-title"] as? String
            self.button = dict["button"] as? String
        }
    }
    
    public func getPaywallDesigns(placementId: String, local: String = Locale.current.identifier) async -> [PaywallDesigns] {
        let paywall = try? await AdaptyManager.shared.asyncGetPaywall(placementId: placementId, local: local)
        guard let paywall else { return [] }
        guard let config = paywall.remoteConfig?.jsonString else { return [] }
        let configString = config.replacingOccurrences(of: "\\", with: "")
        guard let jsonData = configString.data(using: .utf8) else { return [] }
        let modelObject = try? JSONDecoder().decode(AdaptyRemoteConfig.self, from: jsonData)
        guard let designs = modelObject?.paywallDesigns else { return [] }
        return designs
    }
    
    public func getPaywallProducts(placementId: String, local: String = Locale.current.identifier) async throws -> [IapProduct] {
        let adaptyProducts = try await AdaptyManager.shared.asyncGetProducts(placementId: placementId, local: local)
        return adaptyProducts.map { AdaptyIapProduct(product: $0) }
    }
    
    public func getPaywallProduct(placementId: String, productId: String, local: String = Locale.current.identifier) async throws -> IapProduct? {
        let adaptyProducts = try await AdaptyManager.shared.getProduct(placementId: placementId, productId: productId, local: local)
        return adaptyProducts.map { AdaptyIapProduct(product: $0) }
    }
    
    public func getProfile() -> IapProfile? {
        guard let profile = AdaptyManager.shared.profile else { return nil }
        return AdaptyIapProfile(profile: profile)
    }
}



struct AdaptyIapProduct: IapProduct {
        
    var productId: String { product.vendorProductId }
    var price: Decimal { product.price }
    var priceLocal: String? { product.localizedPrice }
    var unit: IapUnit {
        guard let adaptyUnit = product.subscriptionPeriod?.unit else { return .unknown }
        return convertAdaptyPeriodUnit(adaptyUnit: adaptyUnit)
    }
    var numberOfUnits: Int {
        var value = product.subscriptionPeriod?.numberOfUnits ?? 0
        if product.subscriptionPeriod?.unit == .day, value == 7 {
            value = 1
        } else if product.subscriptionPeriod?.unit == .month, value == 3 {
            value = 1
        }
        return value
    }
    var currencyCode: String? { product.currencyCode }
    var currencySymbol: String? { product.currencySymbol }
    var freeUnit: IapUnit {
        if let free = product.introductoryDiscount, free.paymentMode == .freeTrial {
            return convertAdaptyPeriodUnit(adaptyUnit: free.subscriptionPeriod.unit)
        }
        return .unknown
    }
    var freePrice: Decimal {
        if let free = product.introductoryDiscount, free.paymentMode == .freeTrial {
            return free.price
        }
        return 0
    }
    var numberOfFreeUnits: Int {
        if let free = product.introductoryDiscount, free.paymentMode == .freeTrial {
            return free.subscriptionPeriod.numberOfUnits
        }
        return 0
    }
    
    var product: AdaptyPaywallProduct
    
    func convertAdaptyPeriodUnit(adaptyUnit: AdaptyPeriodUnit) -> IapUnit {
        switch adaptyUnit {
        case .day:
            return .day
        case .week:
            return .week
        case .month:
            return .month
        case .year:
            return .year
        case .unknown:
            return .unknown
        }
    }
}

struct AdaptyIapProfile: IAPProfile {
    var profileId: String {
        profile.profileId
    }
    var profile: AdaptyProfile
}
