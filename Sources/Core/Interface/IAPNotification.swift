//
//  IAPNotification.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/5.
//

import Foundation

public protocol IAPNotification: RawRepresentable where RawValue == String {
    /// 开始试用
    static var trialStarted: Self { get }
    /// 手动二次订阅（不包含自动续订）
    static var subscriptionRenewed: Self { get }
    /// 试用转化会员
    static var subscriptionConverted: Self { get }
    /// 交易完成
    static var needUpdatePurchaseState: Self { get }
    /// 交易完成
    static var purchaseCompleted: Self { get }
}
