//
//  IAPManager+RC.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/5.
//

import Foundation
import RC

extension RCManager.NotiType: IAPNotification { }

extension RCManager: IAPManagerInterface {
    
    public var iapNotificationType: any IAPNotification.Type {
        return NotiType.self
    }
    
    
    public func iapInitialize(configParams: any IAPConfiguration, completion: ((IAPError?) -> Void)?) {
        RCManager.shared.buildConfig { acInfo in
            acInfo.publicKey = configParams.iapPublicKey
            acInfo.identify = configParams.iapIdentify
            acInfo.stripe_identify = configParams.iapWebIdentify
            acInfo.userID = configParams.iapUserID
        } completion: { error in
            completion?(error)
        }
        
    }
    
    
    
}
