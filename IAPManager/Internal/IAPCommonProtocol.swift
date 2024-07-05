//
//  IAPCommonProtocol.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/4.
//

import Foundation

public protocol SubscriptionCommonProtocol {
    //开发时是否直接设置为会员，默认非会员
    var debugCloseIap: Bool { get set }
    
    /// 接收到TrialStarted通知
    var trialInfo: SubscriptionTrial? { get set }
    
    //是否自动续订
    var isRenew: Bool { get }

    //是否处于订阅试用期
    var isTrial: Bool { get }

    //是否处于订阅有效期
    var isActive: Bool { get }
}
