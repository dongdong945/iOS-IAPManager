//
//  ProductItem.swift
//  Adpt
//
//  Created by David Li on 2024/4/7.
//

import Foundation
import Adapty
/// 交易结果
public struct PurchasedResult {
    public var isBuySucess: Bool /// 购买操作是否执行成功；
    public var isActive: Bool /// 是否处于订阅有效期；
    public var error: AdaptyError? /// 购买过程中出现的错误；
    public var userCancel:Bool /// 是否是用户手动取消购买操作；
    public var firstDate:Date? /// 用户第一次使用的日期

    ///购买成功的交易id
    public var transactionIdentifier: String?
    ///购买成功的信息
    public var purchasedInfo: AdaptyPurchasedInfo?
    
    public init(isBuySucess: Bool, isActive: Bool, error: AdaptyError? = nil, userCancel: Bool, firstDate: Date? = nil) {
        self.isBuySucess = isBuySucess
        self.isActive = isActive
        self.error = error
        self.userCancel = userCancel
        self.firstDate = firstDate
    }
}


