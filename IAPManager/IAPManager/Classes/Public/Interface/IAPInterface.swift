//
//  IAPInterface.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/4.
//

import Foundation
import FIREvents
import RC

public typealias IAPError = NSError

public typealias IAPPurchaseBlock = (_ result: IAPPurchaseResult) -> Void

/// 内购SDK必须实现的协议
public protocol IAPManagerInterface {
    
    /// 返回内购SDK的实例
    static var shared: Self { get }
    
    ///是否自动续订
    var isRenew: Bool { get }

    ///是否处于订阅试用期
    var isTrial: Bool { get }

    ///是否处于订阅有效期
    var isActive: Bool { get }
    
    /// 个人信息
    var profile: IAPProfile { get }
    
    /// 登录
    func login(uid: String, completion: ((Bool) -> Void)?)
    
    /// 登出
    func logout(completion: ((Bool) -> Void)?)
    
    /// 内购SDK必须要有的几个通知
    var iapNotificationType: any IAPNotification.Type { get }
    
    ///初始化
    func iapInitialize(configParams: IAPConfiguration, completion: ((IAPError?) -> Void)?)
    
    /// 购买方法
    /// - Parameters:
    ///   - productID: 指定购买的产品 ID
    ///   - buyHandle: 购买结果的回调
    func purchase(productID: String, buyHandle: IAPPurchaseBlock?)
    
    /// 购买方法
    /// - Parameters:
    ///   - productID: 指定购买的产品
    ///   - buyHandle: 购买结果的回调
    func purchase(product: IAPProduct, buyHandle: IAPPurchaseBlock?)
    
    /// 恢复方法
    /// - Parameters:
    ///   - handle: 恢复结果的回调
    func restore(handle: IAPPurchaseBlock?)
    
    /// 获取产品列表
    /// - Parameter offerOrPaywall: offerID 或者 paywallID
    /// - Returns: 获取的Product 列表
    func getProducts(offerOrPaywall: String) -> [IAPProduct]
    
    /// 获取指定placement的产品列表
    ///   - placementID: 外界传递的placementID
    /// - Returns: 获取的Product 列表
    func getProducts(placementID: String) -> [IAPProduct]
    
    /// 获取产品信息
    /// - Parameter productID: 外界传递的offeringID
    /// - Returns: 获取的Product
    func getProduct(productID: String) -> IAPProduct?
}


