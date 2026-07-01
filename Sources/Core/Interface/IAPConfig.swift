//
//  IAPConfig.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/5.
//

import Foundation
import UIKit

public typealias IAPConfigInit = IAPConfiguration

/// IAPManager 初始化需要的配置
public protocol IAPConfiguration {
    
    /// 项目所有的placement
    var iapPlacements: [String] { set get }
    
    /// 各个平台配置的apiKey
    var iapPublicKey: String { set get }
    
    /// 各个平台获取移动端订阅信息的配置
    /// 比如RC后台配置的Entitlement，或者 Adapty的Access level
    var iapIdentify: String { set get }
    
    /// 各个平台获取Web订阅信息的配置
    /// 比如[RC/Adapty]集成Stripe以后针对web端配置的产品列表的[Entitlement/Access level]
    var iapWebIdentify: String? { set get }
    
    /// 指定IAP的用户id
    var iapUserID: String? { set get }
}
