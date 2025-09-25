//
//  IAPManager+Adapt.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/8.
//
import Foundation
import Adapty
import StoreKit
#if canImport(IAPManagerCore)
import IAPManagerCore
#endif

extension AdaptyManager.NotiType: IAPNotification {}

extension AdaptyPurchaseResult: IAPTranscation {}

extension Adpt.PurchasedResult: IAPPurchaseResult {
    
    public var iapTransaction: IAPTranscation? {
        return purchasedInfo
    }
    
}

struct AdaptyPaywallProductImpl: IAPProduct {
    
    var introDiscountUnit: IAPUnit?
    var numberOfIntroDiscountUnits: Int?
    var introDiscountPrice: Decimal?
    var introDiscountPriceString: String?
    
    var productId: String
    
    var price: Decimal
    
    var priceLocal: String?
    
    var unit: IAPUnit
    
    var numberOfUnits: Int
    
    var currencyCode: String?
    
    var currencySymbol: String?
    
    var freeUnit: IAPUnit
    
    var freePrice: Decimal
    
    var numberOfFreeUnits: Int
    
    var priceFormat: NumberFormatter?
    
    let product: AdaptyPaywallProduct
    
    init(product: AdaptyPaywallProduct) {
        self.product = product
        productId = product.vendorProductId
        price = product.price
        priceLocal = product.localizedPrice
        if let unit = product.subscriptionPeriod?.unit {
            self.unit = unit.iapUnit
        } else {
            self.unit = .unknown
        }
        numberOfUnits = product.subscriptionPeriod?.numberOfUnits ?? 0
        currencyCode = product.currencyCode
        currencySymbol = product.currencySymbol
        if let subscriptionOffer = product.subscriptionOffer,
           subscriptionOffer.paymentMode == .freeTrial {
            freeUnit = subscriptionOffer.subscriptionPeriod.unit.iapUnit
            freePrice = subscriptionOffer.price
            numberOfFreeUnits = subscriptionOffer.numberOfPeriods
        } else {
            freeUnit = .unknown
            freePrice = 0
            numberOfFreeUnits = 0
        }
        
        if let introOffer = product.subscriptionOffer,
           introOffer.offerType == .introductory {
            introDiscountUnit = introOffer.subscriptionPeriod.unit.iapUnit
            introDiscountPrice = introOffer.price
            introDiscountPriceString = introOffer.localizedPrice
            numberOfFreeUnits = introOffer.numberOfPeriods
        }
        
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        if let sk1Product = product.sk1Product {
            formatter.locale = sk1Product.priceLocale
        } else if #available(iOS 15.0, *), let sk2Product = product.sk2Product {
            formatter.locale = sk2Product.priceFormatStyle.locale
        }
        priceFormat = formatter
    }
    
}

extension AdaptySubscriptionPeriod.Unit {
    
    var iapUnit: IAPUnit {
        switch self {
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

extension AdaptyPaywall: IAPOfferOrPaywall {
    
    public func getProductList() async -> [IAPProduct] {
        let res = (try? await Adapty.getPaywallProducts(paywall: self)) ?? []
        return res.map { AdaptyPaywallProductImpl(product: $0) }
    }
    
    public func logShow() {
        Adapty.logShowPaywall(self)
    }
    
    public var remoteConfigString: String? {
        return remoteConfig?.jsonString
    }
    
}

extension AdaptyManager: IAPManagerInterface {
    
    public static var instance: IAPManagerInterface {
        return shared
    }
    
    public static var iapNotificationType: any IAPNotification.Type {
        return NotiType.self
    }
    
    public var iapSubID: String? {
        return AdaptyManager.shared.profile?.profileId
    }
    
    public func login(uid: String, completion: ((Bool) -> Void)?) {
        Adapty.identify(uid) { err in
            completion?(err == nil)
        }
    }
    
    public func logout(completion: ((Bool) -> Void)?) {
        Adapty.logout { err in
            completion?(err == nil)
        }
    }
    
    public func iapInitialize(configParams: any IAPConfiguration, completion: (((any Error)?) -> Void)?) {
        AdaptyManager.shared.activate(
            key: configParams.iapPublicKey,
            level: configParams.iapIdentify
        ) { profile, isActive, autoRenew in
                completion?(nil)
        }
    }
    
    public func purchase(product: any IAPProduct, buyHandle: IAPPurchaseBlock?) {
        AdaptyManager.shared.makePurchase(product: (product as! AdaptyPaywallProductImpl).product) { purchasedResult in
            buyHandle?(purchasedResult)
        }
    }
    
    public func restore(handle: IAPPurchaseBlock?) {
        AdaptyManager.shared.restorePurchases { purchasedResult in
            handle?(purchasedResult)
        }
    }
    
    public func getOfferingOrPaywall(
        placementID: String,
        completion: ((IAPOfferOrPaywall?) -> Void)?
    ) {
        AdaptyManager.shared.getPaywall(placementId: placementID) { res in
            switch res {
                case .success(let success):
                    completion?(success)
                case .failure:
                    completion?(nil)
            }
        }
    }
    
    public func setAttribution(_ name: IAPAttribution, value: String?) {
        assertionFailure("setAttribution not supported")
    }
    
    public func updateProfile(_ name: IAPProfileCategory, value: String?) {
        guard let value else {
            return
        }
        
        Task {
            do {
                switch name {
                case .amplitudeDeviceId:
                    try await updateAdaptyProfile(amplitudeDeviceId: value)
                case .mixpanelUserId:
                    try await updateAdaptyProfile(mixpanelUserId: value)
                case .oneSignalSubscriptionId:
                    try await updateAdaptyProfile(oneSignalSubscriptionId: value)
                case .custom(let k):
                    try await updateAdaptyProfile(customProperty: value, key: k)
                }
            } catch {
                print(error)
            }
        }
    }
    
    public func isActive(for accessLevel: String) -> Bool {
        let userDefaultsKey = "\(accessLevel).isIapActive"
        guard let result = self.profile?.accessLevels[accessLevel] else {
            return UserDefaults.standard.bool(forKey: userDefaultsKey)
        }
        
        UserDefaults.standard.set(result.isActive, forKey: userDefaultsKey)
        return result.isActive
    }
    
    public func checkEligibility(
        for product: any IAPProduct,
        completion: ((Bool) -> Void)?
    ) {
        let hasIntro: Bool
        if product.introDiscountPrice == nil {
            hasIntro = false
        } else {
            hasIntro = true
        }
        DispatchQueue.main.async {
            completion?(hasIntro)
        }
    }
}
