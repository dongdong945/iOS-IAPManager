//
//  IAP+ext.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/8.
//

import Foundation

public extension IAPManager {
    
    func getAveragePrice(productID: String, per: Float) -> String {
        guard let product = getProduct(productID: productID) else {
            return ""
        }
        
        let totalPriceStr = product.priceLocal
        let currencySymble = product.currencySymbol ?? "$"
        let perPrice = floor(((product.price as NSDecimalNumber).floatValue / per) * 100) / 100

        if totalPriceStr?.hasSuffix(currencySymble) == true {
            return String(format: "%.2f%@", perPrice, currencySymble)
        } else {
            return String(format: "%@%.2f", currencySymble, perPrice)
        }
    }
    
    
    /// 获取订阅价格
    /// - Parameter productID: 购买的产品ID
    /// - Returns: 产品价格信息，类型是Double和String构成的元祖，即既包含价格的纯数字，也包含字符串
    func getSubscriptionPrice(productID: String) -> (num: Double, str: String) {
        guard let product = getProduct(productID: productID) else {
            return (0, "")
        }
        let value = (product.price as NSDecimalNumber).doubleValue
        return (
            value,
            product.priceLocal ?? "$\(value)"
        )
    }
    
    /// 获取免费试用天数
    /// - Parameter productId: 订阅类型的产品ID
    /// - Returns: 免费试用天数
    func getFreeTrailDayCount(productId: String) -> Int {
        guard let product = getProduct(productID: productId) else {
            return 0
        }
        let count: Int
        switch product.freeUnit {
            case .unknown: count = 0
            case .day: count = 1
            case .week: count = 7
            case .month: count = 30
            case .quarter: count = 90
            case .year: count = 365
        }
        return product.numberOfFreeUnits * count
    }
}
