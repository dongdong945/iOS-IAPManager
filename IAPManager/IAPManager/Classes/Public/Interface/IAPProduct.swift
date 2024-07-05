//
//  IAPProduct.swift
//  IAPManager
//
//  Created by chaichai on 2024/7/4.
//

import Foundation

public typealias IapUnit = IAPUnit

public enum IAPUnit: String {
    case day
    case week
    case month
    case quarter
    case year
    case unknown = ""
    
    public var title: String {
        switch self {
        case .day:
            return "daily"
        case .week:
            return "weekly"
        case .month:
            return "monthly"
        case .quarter:
            return "quarterly"
        case .year:
            return "yearly"
        case .unknown:
            return ""
        }
    }
}

public typealias IapProduct = IAPProduct

public protocol IAPProduct {
    var productId: String { get }
    var price: Decimal { get }
    var priceLocal: String? { get }
    var unit: IAPUnit { get }
    var numberOfUnits: Int { get }
    var currencyCode: String? { get }
    var currencySymbol: String? { get }
    var freeUnit: IAPUnit { get }
    var freePrice: Decimal { get }
    var numberOfFreeUnits: Int { get }
}

