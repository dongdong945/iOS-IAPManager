//
//  IAPPurchase.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/8.
//

import Foundation
#if canImport(RC)
import RC
#endif

#if canImport(Adpt)
import Adpt
#endif

public struct IAPPurchaseSDK {
    let sdk: IAPManagerInterface.Type

    public static let empty: IAPPurchaseSDK = .init(sdk: EmptyPurchase.self)
    
#if canImport(RC)
    public static let rc: IAPPurchaseSDK = .init(sdk: RCManager.self)
#endif
    
#if canImport(Adpt)
    public static let adapty: IAPPurchaseSDK = .init(sdk: AdaptyManager.self)
#endif
    
    public static func create(_ type: IAPManagerInterface.Type) -> Self {
        return .init(sdk: type)
    }
    
    internal var platform: IAPManagerInterface { sdk.instance }
    
    internal var isEmpty: Bool {
        return sdk is EmptyPurchase.Type
    }
}
