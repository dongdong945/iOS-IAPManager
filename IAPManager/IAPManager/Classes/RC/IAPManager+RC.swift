//
//  IAPManager+RC.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/5.
//

import Foundation
import AppTrackingTransparency
import AdSupport
import RevenueCat
import RC

extension RCManager.NotiType: IAPNotification { }

extension RC.PurchaseResult: IAPPurchaseResult {
    
    public var error: (any CustomNSError)? {
        return self.error
    }
    
    public var transaction: (any IAPTranscation)? {
        return transaction
    }
}

struct RCCustonInfo: IAPProfile {
    var profileId: String { uid }
    
    let uid: String
}

extension Package: IAPProduct {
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
    
}

extension RCManager: IAPManagerInterface {
    
    public var iapNotificationType: any IAPNotification.Type {
        return NotiType.self
    }
    
    
    public func iapInitialize(configParams: any IAPConfiguration, completion: ((IAPError?) -> Void)?) {
        buildConfig { acInfo in
            acInfo.publicKey = configParams.iapPublicKey
            acInfo.identify = configParams.iapIdentify
            acInfo.stripe_identify = configParams.iapWebIdentify
            acInfo.userID = configParams.iapUserID
        } completion: { error in
            completion?(error)
        }
        
        enableRevenueCatIDFA()
        
        PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 5) as? NSError)?.code ?? 0, userInfo: nil)
        PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil)
        
    }
    
    public func purchase(productID: String, buyHandle: IAPPurchaseBlock?) {
        purchases(productID: productID, completion: buyHandle)
    }
    
    public func purchase(product: IAPProduct, buyHandle: IAPPurchaseBlock?) {
        purchases(package: product as! Package, completion: buyHandle)
    }
    
    public func restore(handle: IAPPurchaseBlock?) {
        guard let block = handle else {
            return
        }
        restore(completion: block)
    }
    
    public var profile: any IAPProfile {
        return RCCustonInfo(uid: Purchases.shared.appUserID)
    }
    
    public func getProducts(offerOrPaywall: String) -> [any IAPProduct] {
        return getPackges(offerID: offerOrPaywall)
    }

    public func getProducts(placementID: String) -> [any IAPProduct] {
        return self.getPackges(forPlacement: placementID)
    }
    
    public func getProduct(productID: String) -> (any IAPProduct)? {
        return nil
    }
    
}


extension RCManager {
    ///开启RC的 idfa
    private func enableRevenueCatIDFA() {
        if #available(iOS 14, *) {
            if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
                ATTrackingManager.requestTrackingAuthorization { status in
                    // 不管最终授权状态如何，直接设置属性
                    Purchases.shared.attribution.setAttributes([
                        "$idfa": ASIdentifierManager.shared().advertisingIdentifier.uuidString
                    ])
                    if #available(iOS 14.3, *) {
                        Purchases.shared.attribution.enableAdServicesAttributionTokenCollection()
                    } else {
                        // Fallback on earlier versions
                    }
                    Purchases.shared.attribution.collectDeviceIdentifiers()
                }
            } else {
                // 不管最终授权状态如何，直接设置属性
                Purchases.shared.attribution.setAttributes([
                    "$idfa": ASIdentifierManager.shared().advertisingIdentifier.uuidString
                ])
                if #available(iOS 14.3, *) {
                    Purchases.shared.attribution.enableAdServicesAttributionTokenCollection()
                } else {
                    // Fallback on earlier versions
                }
                Purchases.shared.attribution.collectDeviceIdentifiers()
            }
        } else {
            Purchases.shared.attribution.setAttributes([
                "$idfa": ASIdentifierManager.shared().advertisingIdentifier.uuidString
            ])
            Purchases.shared.attribution.collectDeviceIdentifiers()
        }

    }
    
    
}
