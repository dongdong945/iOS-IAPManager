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

extension AdaptyPaywallProduct: IAPProduct {
        
    public var priceFormat: NumberFormatter? {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = skProduct.priceLocale
        return formatter
    }
    
    public var productId: String { return vendorProductId }

    public var priceLocal: String? { return localizedPrice }
    
    public var unit: IAPUnit {
        guard let adaptyUnit = subscriptionPeriod?.unit else { return .unknown }
        return convertAdaptyPeriodUnit(adaptyUnit: adaptyUnit)
    }
    
    public var numberOfUnits: Int {
        let value = subscriptionPeriod?.numberOfUnits ?? 0
        return value
    }
    
    public var freeUnit: IAPUnit {
        if let free = introductoryDiscount, free.paymentMode == .freeTrial {
            return convertAdaptyPeriodUnit(adaptyUnit: free.subscriptionPeriod.unit)
        }
        return .unknown
    }
    public var freePrice: Decimal {
        if let free = introductoryDiscount, free.paymentMode == .freeTrial {
            return free.price
        }
        return 0
    }
    public var numberOfFreeUnits: Int {
        if let free = introductoryDiscount, free.paymentMode == .freeTrial {
            return free.subscriptionPeriod.numberOfUnits
        }
        return 0
    }
    
    private func convertAdaptyPeriodUnit(adaptyUnit: AdaptyPeriodUnit) -> IAPUnit {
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

extension AdaptyManager.NotiType: IAPNotification {}

extension AdaptyPurchasedInfo: IAPTranscation {
    public var sk1Transaction: SKPaymentTransaction? {
        return self.transaction
    }
}

extension Adpt.PurchasedResult: IAPPurchaseResult {
    
    public var iapTransaction: IAPTranscation? {
        return purchasedInfo
    }
    
}

extension AdaptyPaywall: IAPOfferOrPaywall {
    
    public func getProductList() async -> [IAPProduct] {
        let res = try? await Adapty.getPaywallProducts(paywall: self)
        return res ?? []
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
        AdaptyManager.shared.makePurchase(product: product as! AdaptyPaywallProduct) { purchasedResult in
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
       
    }
    
    public func updateProfile(_ name: IAPProfileCategory, value: String?) {
        switch name {
            case .amplitudeDeviceId:
                updateAdaptyProfile(amplitudeDeviceId: value)
            case .mixpanelUserId:
                updateAdaptyProfile(mixpanelUserId: value)
            case .oneSignalSubscriptionId:
                updateAdaptyProfile(oneSignalSubscriptionId: value)
            case .custom(let k):
                if let v = value {
                    try? updateAdaptyProfile(customProperty: v, key: k)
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
}
