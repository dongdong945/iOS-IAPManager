//
//  IAPManager+RC.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/5.
//

import Foundation
import RevenueCat
#if canImport(IAPManagerCore)
import IAPManagerCore
#endif

extension RC.NotiType: IAPNotification { }

extension Offering: IAPOfferOrPaywall {
    
    public func getProductList() async -> [IAPProduct] {
        return availablePackages
    }
    
}

extension StoreTransaction: IAPTranscation {  }

extension RC.PurchaseResult: IAPPurchaseResult {
    
    public var iapTransaction: IAPTranscation? {
        return transaction
    }
}

extension Package: IAPProduct {
    
    public var priceFormat: NumberFormatter? {
        return storeProduct.priceFormatter
    }
    
    public var productId: String {
        return storeProduct.productIdentifier
    }
    
    public var price: Decimal {
        return storeProduct.price
    }
    
    public var priceLocal: String? {
        return storeProduct.localizedPriceString
    }
    
    public var unit: IAPUnit {
        guard let period = storeProduct.subscriptionPeriod else {
            return .unknown
        }
        switch period.unit {
            case .day: return .day
            case .week: return .week
            case .month: return .month
            case .year: return .year
        }
    }
    
    public var numberOfUnits: Int {
        return storeProduct.subscriptionPeriod?.value ?? 0
    }
    
    public var currencyCode: String? {
        return storeProduct.currencyCode
    }
    
    public var currencySymbol: String? {
        guard let code = currencyCode,
              let symbol = NSLocale(localeIdentifier: code).displayName(forKey: .currencySymbol, value: code) else {
            return "$"
        }
        return symbol
    }
    
    public var freeUnit: IAPUnit {
        
        guard let introDiscount = storeProduct.introductoryDiscount,
              introDiscount.paymentMode == .freeTrial else {
            return .unknown
        }

        let period = introDiscount.subscriptionPeriod
        
        switch period.unit {
            case .day: return .day
            case .week: return .week
            case .month: return .month
            case .year: return .year
        }
    }
    
    public var freePrice: Decimal {
        guard let introDiscount = storeProduct.introductoryDiscount,
              introDiscount.paymentMode == .freeTrial else {
            return 0
        }
        return introDiscount.price
    }
    
    public var numberOfFreeUnits: Int {
        
        guard let introDiscount = storeProduct.introductoryDiscount,
              introDiscount.paymentMode == .freeTrial else {
            return 0
        }

        return introDiscount.subscriptionPeriod.value
    }
    
    public var introDiscountUnit: IAPUnit? {
        guard let introDiscount = storeProduct.introductoryDiscount,
              introDiscount.type == .introductory else {
            return nil
        }

        let period = introDiscount.subscriptionPeriod
        
        switch period.unit {
            case .day: return .day
            case .week: return .week
            case .month: return .month
            case .year: return .year
        }
    }

    public var numberOfIntroDiscountUnits: Int? {
        guard let introDiscount = storeProduct.introductoryDiscount,
              introDiscount.type == .introductory else {
            return nil
        }
        return introDiscount.subscriptionPeriod.value
    }

    public var introDiscountPrice: Decimal? {
        guard let introDiscount = storeProduct.introductoryDiscount,
              introDiscount.type == .introductory else {
            return nil
        }
        return introDiscount.price
    }
    
    public var introDiscountPriceString: String? {
        guard let introDiscount = storeProduct.introductoryDiscount,
              introDiscount.type == .introductory else {
            return nil
        }
        return introDiscount.localizedPriceString
    }
}

extension RCManager: IAPManagerInterface {
    
    public static var instance: IAPManagerInterface {
        return shared
    }
    
    public static var iapNotificationType: any IAPNotification.Type {
        return NotiType.self
    }
    
    public var iapSubID: String? {
        return Purchases.shared.appUserID
    }
    
    public func iapInitialize(configParams: any IAPConfiguration, completion: ((Error?) -> Void)?) {
        buildConfig { acInfo in
            acInfo.publicKey = configParams.iapPublicKey
            acInfo.identify = configParams.iapIdentify
            acInfo.stripe_identify = configParams.iapWebIdentify
            acInfo.userID = configParams.iapUserID
        } completion: { error in
            completion?(error)
        }
    }
    
    public func purchase(product: IAPProduct, buyHandle: IAPPurchaseBlock?) {
        makePurchase(package: product as! Package, completion: buyHandle)
    }
    
    public func restore(handle: IAPPurchaseBlock?) {
        doRestore(completion: handle)
    }
    
    public func getOfferingOrPaywall(placementID: String, completion: (((any IAPOfferOrPaywall)?) -> Void)?) {
        Purchases.shared.getOfferings { offers, error in
            let res = offers?.currentOffering(forPlacement: placementID)
            completion?(res)
        }
    }
    
    public func setAttribution(_ name: IAPAttribution, value: String?) {
        let att = Purchases.shared.attribution
        switch name {
            case .adjustID:
                att.setAdjustID(value)
            case .appsFlyerID:
                att.setAppsflyerID(value)
            case .fBAnonID:
                att.setFBAnonymousID(value)
            case .mpParticleID:
                att.setMparticleID(value)
            case .oneSignalID:
                att.setOnesignalID(value)
            case .oneSignalUserID:
                att.setOnesignalUserID(value)
            case .airshipChannelID:
                att.setAirshipChannelID(value)
            case .cleverTapID:
                att.setCleverTapID(value)
            case .mixpanelDistinctID:
                att.setMixpanelDistinctID(value)
            case .firebaseAppInstanceID:
                att.setFirebaseAppInstanceID(value)
            case .custom(let k):
                if let v = value {
                    att.setAttributes([k: v])
                }
        }
    }
    
    public func updateProfile(_ name: IAPProfileCategory, value: String?) {
        
    }
    
    func isActive(for accessLevel: String) -> Bool {
        Purchases.shared.cachedCustomerInfo?.entitlements[accessLevel]?.isActive ?? false
    }
    
    public func checkEligibility(
        for product: IAPProduct,
        completion: ((Bool) -> Void)?
    ) {
        guard let p = product as? Package else {
            DispatchQueue.main.async {
                completion?(false)
            }
            return
        }
        Purchases.shared
            .checkTrialOrIntroDiscountEligibility(
                product: p.storeProduct
            ) { status in
                DispatchQueue.main.async {
                    completion?(status != .ineligible)
                }
            }
    }
}
