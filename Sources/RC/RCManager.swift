//
//  RCManager.swift
//  OOG104
//
//  Created by maning on 2023/1/5.
//  Copyright © 2023 maning. All rights reserved.
//

import Foundation
import StoreKit
import RevenueCat

/// 交易结果
public struct PurchaseResult {
    public var isBuySucess: Bool /// 购买操作是否执行成功；
    public var isActive:Bool /// 是否处于订阅有效期；
    public var error: PublicError? /// 购买过程中出现的错误；
    public var userCancel:Bool /// 是否是用户手动取消购买操作；
    public var firstDate:Date? /// 用户第一次使用RevenueCat的日期

    ///购买成功的交易id
    public var transactionIdentifier: String?
    ///购买成功的交易
    public var transaction: StoreTransaction?
    
    public init(isBuySucess: Bool, isActive: Bool, error: PublicError? = nil, userCancel: Bool, firstDate: Date? = nil) {
        self.isBuySucess = isBuySucess
        self.isActive = isActive
        self.error = error
        self.userCancel = userCancel
        self.firstDate = firstDate
    }
}

public let RCStoreNotification = "RCManager_Purchase_Transaction_Noti"

public typealias RCErrorBlock = (_ error: PublicError?) -> Void
public typealias RCResultBlock = (_ result: PurchaseResult) -> ()
public typealias RCProductsBlock = (_ products: [StoreProduct], _ error: PublicError?) -> Void

public final class RCManager: NSObject {

    public static let shared = RCManager()

    ///最近一次订阅过期的时间
    private var latestExpireDate: Date?

    //从offerings中获取到的所有订阅类型的数组
    private var packages = [Package]()

    //是否是沙盒测试
    public var isSandbox = false

    //是否自动续订
    public var isRenew: Bool {
        return UserDefaults.standard.bool(forKey: PurchasInfo.isRenew.rawValue)
    }

    //是否处于订阅试用期
    public var isTrial: Bool {
        return UserDefaults.standard.bool(forKey: PurchasInfo.isTrial.rawValue)
    }

    //是否处于订阅有效期
    public var isActive: Bool {
        return UserDefaults.standard.bool(forKey: PurchasInfo.isActive.rawValue)
    }
    private var apiKey = ""
    private var identify = ""
    private var stripe_identify: String?
    
    private var isInitialized = false

    private var offeringPackgesDict: [String: [Package]] = [:]

    private var offerings: Offerings?
    
    override init() {
        super.init()
    }
    
    public func login(uid: String, completion: ((Bool) -> Void)?) {
        let oldSid = Purchases.shared.appUserID
        
        Purchases.shared.logIn(uid) { [weak self] info, suc, error in
            
            Purchases.shared.syncPurchases { synInfo, synErr in
                self?.updatePurchaseInfo(synInfo, false)
            }
            
            completion?(oldSid != Purchases.shared.appUserID)
        }
    }
    
    public func logout(completion: ((Bool) -> Void)?) {
        let oldSid = Purchases.shared.appUserID
        
        Purchases.shared.logOut { [weak self] info, error in
            
            self?.updatePurchaseInfo(info, false)
            
            completion?(oldSid != Purchases.shared.appUserID)
        }
    }
}

extension RCManager {
    public struct AccessInfo {
        ///RevenueCat控制台配置的授权标志符
        public var identify: String = "" //"premium_access"
        ///RevenueCat控制台配置的stripe Entitlement标志符
        public var stripe_identify: String? //"stripe_subscription"
        ///RevenueCat控制台配置的 publickKey
        public var publicKey: String = "" //"appl_SYNuCImdIlmicoOlvlYecoTDuqy"
        ///RevenueCat初始化 userId
        public var userID: String?
    }
}

//MARK: - Enum
extension RCManager {
    public enum NotiType: String {
        /// 开始试用
        case trialStarted = "trialStarted"
        /// 手动二次订阅（不包含自动续订）
        case subscriptionRenewed = "subscriptionRenewed"
        /// 试用转化会员
        case subscriptionConverted = "subscriptionConverted"
        /// 交易完成
        case needUpdatePurchaseState = "needUpdatePurchaseState"
    }

    internal enum PurchasInfo: String {
        ///是否已经同步过订阅状态
//        case syncPurchases = "syncPurchases"

        ///是否自动续订
        case isRenew = "isRenew"
        ///是否处于订阅试用期
        case isTrial = "isTrial"
        ///是否处于订阅有效期
        case isActive = "isActive"
        ///免费使用期结束标志符
        case freeEndDate_Key = "FreeEndDate_Key"

        /// 是否已经标记过开始试用
        case isMarkTrial = "isMarkTrial"
        /// 是否已经标记过转化会员
        case isMarkConvert = "isMarkConvert"
    }
}

//MARK: - SuperWall + Offering
extension RCManager {

    /// 优先级最高的基础配置，初始化时必须优先调用
    /// - Parameter block: 各自的配置信息，必须实现
    public func buildConfig(block: ((_ acInfo: inout AccessInfo) -> Void),
                            completion: RCErrorBlock? = nil) {
        #if DEBUG
        Purchases.logLevel = .debug
        #endif
        var info = AccessInfo()
        block(&info)
        Purchases.configure(withAPIKey: info.publicKey, appUserID: info.userID)
        Purchases.shared.delegate = self
        apiKey = info.publicKey
        identify = info.identify
        stripe_identify = info.stripe_identify

        syncPurchases(completionBlock: completion)

        isInitialized = true
    }

    /// 启动app时同步订阅状态
    /// - Parameter completion: 调用方法后返回的block回调，相关参数：
    /// error：同步过程中出现的错误
    public func syncPurchases(completionBlock completion: RCErrorBlock? = nil) {
        let synKey = "RC.Syn." + apiKey
        if UserDefaults.standard.bool(forKey: synKey) {
            getOfferings(completionBlock: completion)
        }else {
            if let receiptURL = Bundle.main.appStoreReceiptURL {
                do{
                    let receiptData = try Data(contentsOf: receiptURL)
                    if receiptData.count > 0 {
                        Purchases.shared.syncPurchases { [weak self] purchaserInfo, error in
                            if error == nil {
                                UserDefaults.standard.set(true, forKey: synKey)
                                UserDefaults.standard.synchronize()

                                self?.getOfferings(completionBlock: completion)
                            }else {
                                completion?(error)
                            }
                        }
                    }else {
                        getOfferings(completionBlock: completion)
                    }
                }catch {
                    getOfferings(completionBlock: completion)
                }
            }else {
                let publicError = PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 9) as? NSError)?.code ?? 0, userInfo: nil)
                completion?(publicError)
            }
        }
    }



    /// 获取Packages，得到订阅类型等信息
    /// - Parameters:
    ///   - offerID: 外界传递的offering ID
    ///   - completion: 调用方法后返回的block回调
    /// - Returns:  所需的Package数组
    public func getPackges(offerID: String, _ completion: RCErrorBlock? = nil) -> [Package] {
        guard Purchases.isConfigured else {
            let publicError = PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil)
            completion?(publicError)
            return []
        }

        guard offeringPackgesDict.count > 0 else {
            let publicError = PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 32) as? NSError)?.code ?? 0, userInfo: nil)
            completion?(publicError)
            return []
        }

        return offeringPackgesDict[offerID] ?? []
    }


    /// 获取Offerings，得到订阅类型等信息
    /// - Parameter completion: 调用方法后返回的block回调，相关参数：
    /// error：同步过程中出现的错误
    public func getOfferings(completionBlock completion: RCErrorBlock? = nil) {
        guard Purchases.isConfigured else {
            let publicError = PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil)
            completion?(publicError)
            return
        }

        Purchases.shared.getOfferings() { [weak self] offerings, error in
            guard let self = self else { return }

            self.offerings = offerings
            offerings?.all.values.forEach { offering in
                self.packages.append(contentsOf: offering.availablePackages)

                self.offeringPackgesDict[offering.identifier] = offering.availablePackages
            }

            if error == nil {
                self.updatePurchaseInfo()
            }

            completion?(error)
        }
    }

    ///  获取产品信息数组
    /// - Parameters:
    ///   - offeringID: 外界传递的offeringID
    ///   - block: 调用后传递StoreProduct数组的callback
    public func getProducts(withOfferingID offeringID: String, completion block: RCProductsBlock?) {
        guard Purchases.isConfigured else {
            let publicError = PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil)
            block?([], publicError)
            return
        }

        Purchases.shared.getOfferings { offerings, error in
            var products = [StoreProduct]()

            if let offering = offerings?.offering(identifier: offeringID) {
                offering.availablePackages.forEach { package in
                    products.append(package.storeProduct)
                }
            }else if let offering = offerings?.current {
                offering.availablePackages.forEach { package in
                    products.append(package.storeProduct)
                }
            }

            block?(products, error)
        }
    }

    /// 购买操作
    /// - Parameters:
    ///   - product: 购买所需的SKProduct实例
    ///   - completion: 购买完成后的callback
    public func purchases(product: SKProduct, completion: RCResultBlock?) {
        purchases(productID: product.productIdentifier, completion: completion)
    }

    /// 购买操作
    /// - Parameters:
    ///   - product: 购买所需的SKProductID
    ///   - completion: 购买完成后的callback
    public func purchases(productID: String, completion: RCResultBlock?) {

        guard isInitialized else {
            let result = PurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
            completion?(result)
            return
        }

        if packages.count > 0 {
            if let package = packages.filter({ $0.storeProduct.productIdentifier == productID }).first {
                purchases(package: package, completion: completion)
            }else {
                let result = PurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 5) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
                completion?(result)
            }
        }else {
            getOfferings { [weak self] error in
                guard let self = self, error == nil else {
                    let result = PurchaseResult(isBuySucess: false, isActive: false, error: error, userCancel: false, firstDate: nil)
                    completion?(result)
                    return
                }

                if self.packages.count > 0 {
                    self.purchases(productID: productID, completion: completion)
                }else {
                    let result = PurchaseResult(isBuySucess: false, isActive: false, error: error, userCancel: false, firstDate: nil)
                    completion?(result)
                }
            }
        }
    }


    /// 购买操作
    /// - Parameters:
    ///   - package: 外界传入的package
    ///   - completion: 购买完成后的callback
    public func purchases(package: Package, completion: RCResultBlock?) {
        let expDate = self.latestExpireDate

        Purchases.shared.purchase(package: package) { [weak self] (transaction, purchaserInfo, error, userCancelled) in

            guard let self = self else {
                let result = PurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 0) as? NSError)?.code ?? 0, userInfo: nil), userCancel: true, firstDate: purchaserInfo?.firstSeen)
                completion?(result)
                return
            }

            if userCancelled {
                let result = PurchaseResult(isBuySucess: false, isActive: false, error: nil, userCancel: true, firstDate: purchaserInfo?.firstSeen)
                completion?(result)
                return
            }

            self.updatePurchaseInfo(purchaserInfo, true)

            if let limitDate = expDate,//在本次订阅之前的过期时间（即有订阅）
               let entitlement = purchaserInfo?.entitlements[self.identify],
               entitlement.isActive,//本次订阅成功
               let curPurchaseDate = purchaserInfo?.purchaseDate(forEntitlement: entitlement.identifier),//本次订阅的最近的购买时间
               limitDate < curPurchaseDate {
                NotificationCenter.send(.subscriptionRenewed, nil, ["product_id": entitlement.productIdentifier.components(separatedBy: ".").last ?? ""])
            }

            let activeState = purchaserInfo?.entitlements[self.identify]?.isActive

            if activeState == true {
                if let ent = purchaserInfo?.entitlements[self.identify],
                   ent.periodType == .trial,
                   UserDefaults.standard.bool(forKey: PurchasInfo.isMarkTrial.rawValue) == false {
                    UserDefaults.standard.set(true, forKey: PurchasInfo.isMarkTrial.rawValue)
                    UserDefaults.standard.synchronize()
                    NotificationCenter.send(.trialStarted, nil, [
                        "product_id": ent.productIdentifier.components(separatedBy: ".").last ?? "",
                        "activated_time": "\(ent.latestPurchaseDate?.timeIntervalSince1970 ?? 0)",
                        "expired_time": "\(ent.expirationDate?.timeIntervalSince1970 ?? 0)",
                        "transaction_id": transaction?.transactionIdentifier ?? "",
                        "sub_id": purchaserInfo?.originalAppUserId ?? ""
                    ])
                }

                var result = PurchaseResult(isBuySucess: true, isActive: true, error: nil, userCancel: false, firstDate: purchaserInfo?.firstSeen)
                result.transactionIdentifier = transaction?.transactionIdentifier
                result.transaction = transaction
                NotificationCenter.default.post(name: .init(RCStoreNotification), object: transaction?.sk1Transaction)
                completion?(result)
                return
            }

            let result = PurchaseResult(isBuySucess: false, isActive: false, error: error, userCancel: false, firstDate: purchaserInfo?.firstSeen)
            completion?(result)
        }
    }

    /// 恢复购买
    /// - Parameter completion: 执行恢复购买后的callback
    public func restore(completion: @escaping RCResultBlock) {
        guard isInitialized else {
            let result = PurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
            completion(result)
            return
        }

        Purchases.shared.restorePurchases { [weak self] (purchaserInfo, error) in
            guard let self = self else {
                let result = PurchaseResult(isBuySucess: false, isActive: false, error: error, userCancel: false, firstDate: nil)
                completion(result)
                return
            }

            if error == nil {
                if let entitlement = purchaserInfo?.entitlements {
                    self.parseEntitlement(entitlements: entitlement, subID: purchaserInfo?.originalAppUserId)
                }

                let result = PurchaseResult(isBuySucess: self.isActive, isActive: self.isActive, error: error, userCancel: false, firstDate: nil)
                completion(result)
                return
            }

            let result = PurchaseResult(isBuySucess: false, isActive: false, error: error, userCancel: false, firstDate: nil)
            completion(result)
        }
    }

    private func updatePurchaseInfo(_ customInfo: CustomerInfo? = nil, _ canSendEventsNoti: Bool = true) {
        if let info = customInfo {
            latestExpireDate = info.latestExpirationDate
            parseEntitlement(entitlements: info.entitlements, subID: info.originalAppUserId, canSendEventsNoti)
        }else {
            Purchases.shared.getCustomerInfo(fetchPolicy: .fromCacheOnly) { [weak self] customerInfo, error in
                guard let self = self else { return }
                self.latestExpireDate = customerInfo?.latestExpirationDate
                if let entitlement = customerInfo?.entitlements {
                    self.parseEntitlement(entitlements: entitlement, subID: customerInfo?.originalAppUserId ,canSendEventsNoti)
                }
            }
        }
    }

    private func parseEntitlement(entitlements: EntitlementInfos, subID: String?, _ canSendEventsNoti: Bool = true) {
        
        //是否从试用期转化为正式会员
        func isTrialConvert(_ ent: EntitlementInfo) -> Bool {
            if let freeEndDate = UserDefaults.standard.object(forKey: PurchasInfo.freeEndDate_Key.rawValue) as? Date,
                let lastPurchaseDate = ent.latestPurchaseDate {
                if isActive, lastPurchaseDate >= freeEndDate {
                    return true
                }
            }
            return false
        }
        
        if entitlements.all.isEmpty {
            UserDefaults.standard.set(false, forKey: PurchasInfo.isActive.rawValue)
            UserDefaults.standard.synchronize()
            NotificationCenter.send(.needUpdatePurchaseState)
            return
        }
        
        if let entitlement = entitlements[self.identify] {
            UserDefaults.standard.set((entitlement.periodType == .trial), forKey: PurchasInfo.isTrial.rawValue)
            if entitlement.periodType == .trial, let endDate = entitlement.expirationDate {
                UserDefaults.standard.set(endDate, forKey: PurchasInfo.freeEndDate_Key.rawValue)
            }
            UserDefaults.standard.set(entitlement.isActive, forKey: PurchasInfo.isActive.rawValue)
            UserDefaults.standard.set(entitlement.willRenew, forKey: PurchasInfo.isRenew.rawValue)
            UserDefaults.standard.synchronize()
            NotificationCenter.send(.needUpdatePurchaseState)
            
            if canSendEventsNoti {
                if isTrialConvert(entitlement) {
                    if UserDefaults.standard.bool(forKey: PurchasInfo.isMarkConvert.rawValue) == false {
                        UserDefaults.standard.set(true, forKey: PurchasInfo.isMarkConvert.rawValue)
                        UserDefaults.standard.synchronize()
                        NotificationCenter.send(.subscriptionConverted, nil, [
                            "product_id": entitlement.productIdentifier,
                            "sub_id": subID ?? ""
                        ])
                    }
                }
            }
        } else {
            UserDefaults.standard.set(false, forKey: PurchasInfo.isActive.rawValue)
            NotificationCenter.send(.needUpdatePurchaseState)
        }
        
        if let key = stripe_identify,
           let entitlement = entitlements[key],
           isActive == false {
            UserDefaults.standard.set(entitlement.isActive, forKey: PurchasInfo.isActive.rawValue)
            NotificationCenter.send(.needUpdatePurchaseState)
        }
    }
}

//MARK: - Delegate Method
extension RCManager: PurchasesDelegate {
    public func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        updatePurchaseInfo(nil, !packages.isEmpty)
    }

    public func purchases(_ purchases: Purchases, readyForPromotedProduct product: StoreProduct, purchase startPurchase: @escaping StartPurchaseBlock) {

        startPurchase{ [weak self] (transaction, purchaserInfo, error, userCancelled) in
            guard let self = self else { return }
            let activeState = purchaserInfo?.entitlements[self.identify]?.isActive

            if activeState == true {
                //showToast(text: "Buy finish")
                return
            }

            if userCancelled { return }

            //if let errorText = error?.localizedDescription {
            //    showToast(text: "Buy error:\(errorText)")
            //}
        }
    }

}

//MARK: - Private Method
extension RCManager {
    private func getSubscriptionPeriod(product: StoreProduct) -> (type: ProductItem.Period, length: String, freeTrailDayCount: Int) {
        guard let period = product.subscriptionPeriod else { return (.daily, "", 0) }

        var type: ProductItem.Period = .daily

        switch period.unit {
        case .year:
            type = .yearly
        case .month:
            type = (period.value == 3) ? .quarterly : .monthly
        case .week:
            type = .weekly
        case .day:
            type = (period.value == 7) ? .weekly : .daily
        default:
            type = .daily
        }

        var count: Int = 0

        guard let introDiscount = product.introductoryDiscount,
              introDiscount.paymentMode == .freeTrial else { return (type, type.title, count) }

        switch introDiscount.subscriptionPeriod.unit {
        case .day: count = introDiscount.subscriptionPeriod.value
        case .year: count = 365
        case .month: count = 31
        case .week: count = 7
        default: count = 0
        }

        return (type, type.title, count)
    }

    public func getProduct(productID: String) -> StoreProduct? {
        guard Purchases.isConfigured else { return nil }
        guard let package = packages.filter({ $0.storeProduct.productIdentifier == productID }).first else { return nil }
        return package.storeProduct
    }

    private func fectchProductItem(_ productID: String) -> ProductItem? {
        guard Purchases.isConfigured else { return nil }
        guard let product = getProduct(productID: productID) else { return nil }

        let price = product.localizedPriceString

        let subscriptionPeriod: (type: ProductItem.Period, length: String, freeTrailDayCount: Int) = self.getSubscriptionPeriod(product: product)

        let productItem: ProductItem = .init(
            id: product.productIdentifier,
            price: product.priceDecimalNumber.doubleValue,
            priceString: price,
            period: subscriptionPeriod.type,
            freeTrialDays: subscriptionPeriod.freeTrailDayCount,
            isBestValue: false,
            currencyCode: NSLocale(localeIdentifier: product.currencyCode ?? "USD").displayName(forKey: .currencySymbol, value: product.currencyCode ?? "USD") ?? "$"
            )

        return productItem
    }
}

// MARK: - Events 相关
extension RCManager {
    /// 获取平均价格
    /// - Parameter productId: 订阅类型的产品ID
    /// - Parameter per: 对应的平均数。以年平均价格为例，平均数对应周，就是52周。 平均数对应月，就是12月
    /// - Returns:平均价格字符串
    public func getAveragePrice(pruductID: String, per: Float) -> String {
        var perPriceStr = ""
        if let product = getProduct(productID: pruductID) {
            let totalPriceStr = product.localizedPriceString
            let currencySymble = product.priceFormatter?.currencySymbol ?? ""
            let perPrice = floor(((product.price as NSDecimalNumber).floatValue/per) * 100)/100

            if totalPriceStr.hasPrefix(currencySymble) {
                perPriceStr = String(format: "%@%.2f", currencySymble, perPrice)
            }else if totalPriceStr.hasSuffix(currencySymble) {
                perPriceStr = String(format: "%.2f%@", perPrice, currencySymble)
            }else {
                perPriceStr = String(format: "%.2f%@", perPrice, NSLocale(localeIdentifier: product.currencyCode ?? "USD").displayName(forKey: .currencySymbol, value: product.currencyCode ?? "USD") ?? "$")
            }
        }
        return perPriceStr
    }

    /// 获取后台订阅价格
    /// - Parameter productId: 订阅类型的产品ID
    /// - Returns: 订阅价格，元祖类型，包含纯数字和字符串
    public func getSubscriptionPrice(productId: String) -> (num: Double, str: String) {
        if let product = fectchProductItem(productId) {
            return (product.price, product.priceString)
        }
        return (0, "")
    }

    /// 获取免费试用天数
    /// - Parameter productId: 订阅类型的产品ID
    /// - Returns: 免费试用天数
    public func getFreeTrailDayCount(productId: String) -> Int {
        guard let product = getProduct(productID: productId) else { return 0 }
        return getSubscriptionPeriod(product: product).freeTrailDayCount
    }
}

extension NotificationCenter {
    public static func add(_ observer: Any, _ selector: Selector, _ type: RCManager.NotiType, _ object:Any? = nil){
         NotificationCenter.default.addObserver(observer, selector: selector, name: NSNotification.Name(type.rawValue), object: object)
    }

    public static func remove(_ observer:Any, _ type: RCManager.NotiType? = nil, _ object:Any? = nil){
        if let notiName = type {
            NotificationCenter.default.removeObserver(observer, name: NSNotification.Name(notiName.rawValue), object: object)
        }else {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public static func send(_ type: RCManager.NotiType, _ object:Any? = nil, _ userInfo: [AnyHashable : Any]? = nil){
        NotificationCenter.default.post(name: NSNotification.Name(type.rawValue), object: object, userInfo: userInfo)
    }
}

public extension RCManager {
    
    /// 根据传入的Placement返回对应的offer上配置的产品列表
    /// - Parameter place:外界传递的指定的placement
    /// - Returns:  Package数组
    func getPackges(forPlacement place: String) -> [Package] {
        
        guard let offer = getOffer(forPlacement: place) else {
            return []
        }
        
        return offer.availablePackages
    }
    
    /// 根据传入的Placement返回对应的offer
    /// - Parameter place: 指定的placement
    /// - Returns: 对应的offer
    func getOffer(forPlacement place: String) -> Offering? {
        return offerings?.currentOffering(forPlacement: place)
    }
}
