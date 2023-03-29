//
//  IAPManager+Protocol.swift
//  IAPManager
//
//  Created by maning on 2023/3/29.
//

import Foundation
import FIREvents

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
