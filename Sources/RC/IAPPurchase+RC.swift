//
//  IAPPurchase+RC.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/10.
//
import Foundation
#if canImport(IAPManagerCore)
import IAPManagerCore
#endif

extension IAPPurchaseSDK {
     public static let rc: IAPPurchaseSDK = .create(RC.self)
}
