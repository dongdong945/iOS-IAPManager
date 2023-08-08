//
//  IAPManager+Protocol.swift
//  IAPManager
//
//  Created by maning on 2023/3/29.
//

import Foundation
import FIREvents
import RC
import RevenueCat
//TODO: - ⚠️注意：该文件为通用文件，考虑到某些项目不使用superwall，因此设计使用superwall的接口都不能写在该文件中。

public protocol SubscriptionViewEventsProtocol {
    func sendPaywallTrigerEvent(designId: String,
                                productIDs: [String],
                                paywallSource: IAPManager.PaywallSource?,
                                eventsType: FIREvents.IAPManager_Revenue)

    func sendSubscriptionEvent(productID: String, eventsType: FIREvents.IAPManager_Revenue)
}

extension SubscriptionViewEventsProtocol {
    public func sendPaywallTrigerEvent(designId: String,
                                productIDs: [String],
                                paywallSource: IAPManager.PaywallSource?,
                                eventsType: FIREvents.IAPManager_Revenue) {

        let products = productIDs.compactMap{ $0.components(separatedBy: ".").last }.joined(separator: ",")

        let eventModel = IAPManager.EventRevenueModel(paywallSource: paywallSource,
                                                      paywallType: paywallSource?.paywallType ?? "",
                                                      productID: products,
                                                      designId: designId)
        let params = IAPManager.getRevenueEvent(model: eventModel).revenueEventParams
        FIREvents.sendRevenueEvents(event: eventsType, param: params)
    }

    public func sendSubscriptionEvent(productID: String, eventsType: FIREvents.IAPManager_Revenue) {
        var params = [FIREvents.IAPManager_Revenue.Parameter: Any]()
        if let productIdsSuffix = productID.components(separatedBy: ".").last {
            params[.product_id] = productIdsSuffix
            FIREvents.sendRevenueEvents(event: eventsType, param: params)
        }
    }
}

//MARK: - 不论是否使用Superwall都需提供的接口
extension IAPManager {
    /// 获取产品信息
    /// - Parameter productID: 外界传递的offeringID
    /// - Returns: 获取的Product
    public func getProduct(productID: String) -> RevenueCat.StoreProduct? {
        return RCManager.shared.getProduct(productID: productID)
    }
}
