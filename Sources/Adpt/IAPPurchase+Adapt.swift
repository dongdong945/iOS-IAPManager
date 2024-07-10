//
//  IAPPurchase+Adapt.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/10.
//
import Foundation
#if canImport(IAPManagerCore)
import IAPManagerCore
#endif

extension IAPPurchaseSDK {
    public static let adapty: IAPPurchaseSDK = .create(Adpt.self)
}
