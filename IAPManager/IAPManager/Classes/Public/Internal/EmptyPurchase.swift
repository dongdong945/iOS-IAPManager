//
//  EmptyPurchase.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/8.
//

import Foundation

final class EmptyPurchase: IAPManagerInterface {
    
    struct CustomInfo: IAPProfile {
        var profileId: String { uid }
        
        let uid: String
    }
    
    enum EmptyPurchaseNotiType: String, IAPNotification {
        case trialStarted
        case subscriptionRenewed
        case subscriptionConverted
        case needUpdatePurchaseState
    }
    
    static var instance: IAPManagerInterface {
        return EmptyPurchase()
    }
    
    var isRenew: Bool = false
    
    var isTrial: Bool = false
    
    var isActive: Bool = false
    
    var iapUserProfile: IAPProfile? {
        return CustomInfo(uid: "empty")
    }
    
    func login(uid: String, completion: ((Bool) -> Void)?) { }
    
    func logout(completion: ((Bool) -> Void)?) { }
    
    var iapNotificationType: any IAPNotification.Type {
        return EmptyPurchaseNotiType.self
    }
    
    func iapInitialize(configParams: any IAPConfiguration, completion: (((any Error)?) -> Void)?) {
        
    }
    
    func purchase(productID: String, buyHandle: IAPPurchaseBlock?) {
        
    }
    
    func purchase(product: any IAPProduct, buyHandle: IAPPurchaseBlock?) {
        
    }
    
    func restore(handle: IAPPurchaseBlock?) {
        
    }
    
    func getProducts(offerOrPaywall: String) -> [any IAPProduct] {
        return []
    }
    
    func getProducts(placementID: String) -> [any IAPProduct] {
        return []
    }
    
    func getProduct(productID: String) -> (any IAPProduct)? {
        return nil
    }
    
}
