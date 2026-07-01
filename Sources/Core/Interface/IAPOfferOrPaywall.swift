//
//  IAPOfferOrPaywall.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/9.
//

import Foundation

public protocol IAPOfferOrPaywall {
    func getProductList() async -> [IAPProduct]
}
