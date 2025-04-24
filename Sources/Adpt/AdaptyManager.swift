//
//  AdaptyManager.swift
//  SevMinWorkout
//
//  Created by David Li on 2024/3/25.
//

import Foundation
import Adapty


internal typealias PurchasedResultBlock = (_ purchasedResult: Adpt.PurchasedResult) -> Void

internal typealias Adpt = AdaptyManager

internal class AdaptyManager {
    
    static let shared = AdaptyManager()
    private init() {}
    
    var accessLevel: String = ""

    public var profile: AdaptyProfile? {
        didSet {
            DispatchQueue.main.async {
                NotificationCenter.send(.needUpdatePurchaseState)
            }
        }
    }
    
    public typealias UpdateProfileBlock = (_ profile: AdaptyProfile?, _ isActive: Bool, _ autoRenew: Bool) -> Void
    var updateProfileBlock: UpdateProfileBlock?

    var introEligibilities: [String: AdaptyEligibility]?
    
    var vendorOriginalTransactionId: String? {
        guard let accessLevel = self.profile?.accessLevels[accessLevel] else { return nil }
        return self.profile?.subscriptions[accessLevel.vendorProductId]?.vendorOriginalTransactionId
    }

    public var subscriptionId: String? {
        profile?.profileId
    }
    
    ///是否处于订阅有效期
    public var isActive: Bool {
        guard let accessLevel = self.profile?.accessLevels[accessLevel] else {
            return UserDefaults.standard.bool(forKey: "isIapActive")
        }
        UserDefaults.standard.setValue(accessLevel.isActive, forKey: "isIapActive")
        return accessLevel.isActive
    }
    
    ///是否处于订阅试用期
    public var isTrial: Bool {
        return false
    }
    
    //是否是沙盒测试
    public var isSandbox = false

    ///是否自动续订
    public var isRenew: Bool {
        guard let accessLevel = self.profile?.accessLevels[accessLevel] else { return false }
        return accessLevel.willRenew
    }
    
    /// 初始化
    public func activate(key: String, level: String, updateProfile: @escaping UpdateProfileBlock) {
        accessLevel = level
        updateProfileBlock = updateProfile
        Adapty.activate(key) {[weak self] _ in
            self?.loadProfileData()
        }
        Adapty.logLevel = .debug
        Adapty.delegate = self
        setFallbackPaywalls()
    }
    
    /// 获取 Paywall
    public func getPaywall(placementId: String, local: String = Locale.current.identifier, completion:@escaping (Result<AdaptyPaywall, AdaptyError>) -> Void) {
        Adapty.getPaywall(placementId: placementId, locale: local, fetchPolicy: .returnCacheDataElseLoad) {result in
            completion(result)
        }
    }
    public func asyncGetPaywall(placementId: String, local: String = Locale.current.identifier) async throws -> AdaptyPaywall {
        return try await Adapty.getPaywall(placementId: placementId, locale: local)
    }
    
    // 获取 Products
    public func getProducts(by paywall: AdaptyPaywall, completion:@escaping (Result<[AdaptyPaywallProduct], AdaptyError>) -> Void) {
        Adapty.getPaywallProducts(paywall: paywall) { result in
            completion(result)
        }
    }
    
    public func getProducts(by paywall: AdaptyPaywall) async throws -> [AdaptyPaywallProduct] {
        return try await Adapty.getPaywallProducts(paywall: paywall)
    }
    
    public func asyncGetProducts(placementId: String, local: String = Locale.current.identifier) async throws -> [AdaptyPaywallProduct] {
        let paywall = try await asyncGetPaywall(placementId: placementId, local: local)
        let products = try await Adapty.getPaywallProducts(paywall: paywall)
        return products
    }
    
    public func getProduct(placementId: String, productId: String, local: String = Locale.current.identifier) async throws -> AdaptyPaywallProduct? {
        let products = try await asyncGetProducts(placementId: placementId, local: local)
        return products.filter { $0.vendorProductId == productId }.first
    }
    
    public func getProduct(placementIdArray: [String], productId: String, local: String = Locale.current.identifier) async throws -> AdaptyPaywallProduct? {
        for placementId in placementIdArray {
            let products = try await asyncGetProducts(placementId: placementId, local: local)
            if let product = products.filter({ $0.vendorProductId == productId }).first {
                return product
            }
        }
        return nil
    }
    
    // 确保用户有介绍的优惠资格
    private func loadIntroductoryOfferEligibilities(_ products: [AdaptyPaywallProduct], completion:@escaping (AdaptyError?)->()) {
        Adapty.getProductsIntroductoryOfferEligibility(products: products) { [weak self] result in
            switch result {
            case let .success(eligibilities):
                self?.introEligibilities = eligibilities
                completion(nil)
            case let .failure(error):
                completion(error)
            }
        }
    }
    
    // 当 show paywall时，调用 logShowPaywall() 以便记录相关指标
    func logShowPaywall(paywall: AdaptyPaywall) {
        Adapty.logShowPaywall(paywall)
    }
    public func logShow(placementId: String, local: String = Locale.current.identifier) async {
        guard let paywall = try? await asyncGetPaywall(placementId: placementId, local: local) else { return }
        logShowPaywall(paywall: paywall)
    }
    
    public func updateAdaptyProfile(amplitudeDeviceId: String?) {
        // Amplitude.instance().deviceId
        let builder = AdaptyProfileParameters.Builder().with(amplitudeDeviceId: amplitudeDeviceId)
        Adapty.updateProfile(params: builder.build())
    }
    public func updateAdaptyProfile(mixpanelUserId: String?) {
        let builder = AdaptyProfileParameters.Builder().with(mixpanelUserId: mixpanelUserId)
        Adapty.updateProfile(params: builder.build())
    }
    public func updateAdaptyProfile(oneSignalSubscriptionId: String?) {
        let builder = AdaptyProfileParameters.Builder().with(oneSignalSubscriptionId: oneSignalSubscriptionId)
        Adapty.updateProfile(params: builder.build())
    }
    
    public func updateAdaptyProfile(customProperty: String, key: String) throws {
        let builder = try AdaptyProfileParameters.Builder().with(customAttribute: customProperty, forKey: key)
        Adapty.updateProfile(params: builder.build())
    }
    
    public func asyncMakePurchase(product: AdaptyPaywallProduct) async throws -> PurchasedResult {
        let purchasedInfo = try await Adapty.makePurchase(product: product)
        self.profile = purchasedInfo.profile
        var purchasedResult = PurchasedResult(isBuySucess: true, isActive: self.isActive, error: nil, userCancel: false)
        purchasedResult.firstDate = purchasedInfo.transaction.transactionDate
        purchasedResult.transactionIdentifier = purchasedInfo.transaction.transactionIdentifier
        purchasedResult.purchasedInfo = purchasedInfo
        
        self.sendTrialStartedEvent(purchasedInfo: purchasedInfo, vendorProductId: product.vendorProductId)
        
        return purchasedResult
    }
    
    /// 执行购买。 参数product: An AdaptyPaywallProduct object retrieved from the paywall.
    public func makePurchase(product: AdaptyPaywallProduct, completion:@escaping PurchasedResultBlock) {
        Adapty.makePurchase(product: product) { [weak self] result in
            var error: AdaptyError? = nil
            var purchasedInfo: AdaptyPurchasedInfo? = nil
            switch result {
            case let .success(info):
                self?.profile = info.profile
                purchasedInfo = info
            case let .failure(err):
                error = err
            }
            var isUserCancel: Bool = false
            if let error {
                isUserCancel = error.errorCode == AdaptyError.ErrorCode.paymentCancelled.rawValue
            }
            var purchasedResult = PurchasedResult(isBuySucess: false, isActive: false, error: error, userCancel: isUserCancel)
            if let purchasedInfo {
                // 通过profile.accessLevels的vendorProductId与product的vendorProductId进行关联，找到对应的accessLevel
                // 激活状态与accessLevel有关
                if let match = self?.profile?.accessLevels.first(where: { $0.value.vendorProductId == product.vendorProductId }) {
                    purchasedResult.isActive = match.value.isActive
                } else {
                    purchasedResult.isActive = false
                }
                
                purchasedResult.isBuySucess = true
                purchasedResult.firstDate = purchasedInfo.transaction.transactionDate
                purchasedResult.transactionIdentifier = purchasedInfo.transaction.transactionIdentifier
                purchasedResult.purchasedInfo = purchasedInfo
                
                /// 购买成功发送purchaseCompleted通知
                if purchasedResult.isActive {
                    NotificationCenter.send(.purchaseCompleted, purchasedInfo.transaction)
                }
                
                let orginId = purchasedInfo.transaction.original?.transactionIdentifier
                let tranId = purchasedInfo.transaction.transactionIdentifier
                if orginId == nil || tranId == orginId {
                    NotificationCenter.send(
                        .initialPurchase,
                        nil,
                        ["product_id": product.vendorProductId]
                    )
                }
            }
            
            // send Notification: trialStarted
            if let purchasedInfo {
                self?.sendTrialStartedEvent(purchasedInfo: purchasedInfo, vendorProductId: product.vendorProductId)
            }
            
            completion(purchasedResult)
        }
    }
    
    public func asyncRestorePurchases() async throws -> PurchasedResult {
        let profile = try await Adapty.restorePurchases()
        self.profile = profile
        self.updateProfileBlock?(profile, self.isActive, false)
        
        var purchasedResult = PurchasedResult(isBuySucess: true, isActive: self.isActive, error: nil, userCancel: false)
        purchasedResult.firstDate = nil
        purchasedResult.transactionIdentifier = nil
        purchasedResult.purchasedInfo = nil
        return purchasedResult
    }
    
    /// 恢复购买
    /// 通过restore回复的购买结果，只与APP启动时传入的accessLevel有关
    /// 非启动时传入的accessLevel相关的商品，不应该依赖本方法的回调结果
    public func restorePurchases(completion:@escaping PurchasedResultBlock) {
        Adapty.restorePurchases { [weak self] result in
            let error: AdaptyError? = nil
            switch result {
            case let .success(profile):
                self?.profile = profile
                self?.updateProfileBlock?(profile, self?.isActive ?? false, false)
            case let .failure(error):
                print("restorePurchases error \(error.description)")
            }
            
            var purchasedResult = PurchasedResult(isBuySucess: false, isActive: false, error: error, userCancel: false)
            if error == nil {
                purchasedResult.isBuySucess = true
                purchasedResult.isActive = self?.isActive ?? false
                purchasedResult.firstDate = nil
                purchasedResult.transactionIdentifier = nil
                purchasedResult.purchasedInfo = nil
            }
            completion(purchasedResult)
        }
    }
    
    /// 检查用户订阅状态
    public func checkSubscriptionStatus(completion:@escaping (Result<AdaptyProfile, AdaptyError>) -> Void) {
        Adapty.getProfile { [weak self] result in
            completion(result)
            switch result {
            case let .success(profile):
                self?.profile = profile
            case let .failure(error):
                print("checkSubscriptionStatus error \(error.description)")
            }
            completion(result)
        }
    }

    private func checkAndSendConvertEvent() {
        guard let accessLevel = self.profile?.accessLevels[accessLevel] else { return }
        guard let originalTransactionId = self.vendorOriginalTransactionId else { return }
        let freeTrialExpireDateKey = originalTransactionId + "FreeTrialexpireDate"
        
        if accessLevel.activeIntroductoryOfferType == "free_trial" {
            return
        }
        
        //当前已经不是free_trial
        guard let renewDate = accessLevel.renewedAt else { return }
        guard let freeTrialExpireDate = UserDefaults.standard.object(forKey: freeTrialExpireDateKey) as? Date else { return }

        //当前的renewDate 大于或者等于 freetrial 记录的 expireDate 说明是 converted
        if freeTrialExpireDate <= renewDate {
            let sendKey = "convertSend" + originalTransactionId
            if let _ = UserDefaults.standard.object(forKey: sendKey) as? Date {
                // 发送过不再发送
            } else {
                // 没有发送过
                UserDefaults.standard.set(renewDate, forKey: sendKey)
                UserDefaults.standard.synchronize()
                // sendConvertedEvent
                NotificationCenter.send(.subscriptionConverted, nil, [
                    "product_id": accessLevel.vendorProductId,
                    "sub_id": ""
                ])
            }
        }
    }
    
    private func checkAndSendRenewEvent() {
        guard let accessLevel = self.profile?.accessLevels[accessLevel] else { return }
        guard accessLevel.activeIntroductoryOfferType != "free_trial"  && accessLevel.isActive else { return }
        guard let transactionId = self.vendorOriginalTransactionId else { return }
        let expireDateKey = transactionId + "expireDate"
        guard let expireDate = UserDefaults.standard.object(forKey: expireDateKey) as? Date else { return }
        
        let curPurchaseDate = accessLevel.renewedAt
        if let curPurchaseDate, curPurchaseDate > expireDate {
            let sendKey = "renewSend" + transactionId
            if let sendDate = UserDefaults.standard.object(forKey: sendKey) as? Date {
                UserDefaults.standard.set(sendDate, forKey: sendKey)
                UserDefaults.standard.synchronize()
            } else {
                // 没有发送过
                NotificationCenter.send(.subscriptionRenewed, nil, ["product_id": accessLevel.vendorProductId])
                UserDefaults.standard.set(curPurchaseDate, forKey: sendKey)
                UserDefaults.standard.synchronize()
            }
        }
    }
    
    private func savePurchaseDate(){
        guard let accessLevel = self.profile?.accessLevels[accessLevel] else { return }
        guard let renewedDate = accessLevel.renewedAt else { return }
        guard let expireDate = accessLevel.expiresAt else { return }
        guard let transactionId = self.vendorOriginalTransactionId else { return }
        if accessLevel.activeIntroductoryOfferType != "free_trial" {
            let renewDatekey = transactionId + "RenewDate"
            UserDefaults.standard.setValue(renewedDate, forKey: renewDatekey)
            let expireDateKey = transactionId + "expireDate"
            UserDefaults.standard.setValue(expireDate, forKey: expireDateKey)
            UserDefaults.standard.synchronize()
        }
    }
    
    private func sendTrialStartedEvent(purchasedInfo: AdaptyPurchasedInfo, vendorProductId: String) {
        guard let accessLevel = purchasedInfo.profile.accessLevels[self.accessLevel] else { return }
        guard accessLevel.activeIntroductoryOfferType == "free_trial"  && accessLevel.isActive else { return }
        
        if let originalTransactionId = self.vendorOriginalTransactionId {
            let freeTrialExpireDateKey = originalTransactionId + "FreeTrialexpireDate"
            UserDefaults.standard.setValue(accessLevel.expiresAt, forKey: freeTrialExpireDateKey)
            UserDefaults.standard.synchronize()
        }
        
        NotificationCenter.send(.trialStarted, nil, [
            "product_id": vendorProductId,
            "activated_time": "\(accessLevel.activatedAt.timeIntervalSince1970 )",
            "expired_time": "\(accessLevel.expiresAt?.timeIntervalSince1970 ?? 0)",
            "transaction_id": purchasedInfo.transaction.transactionIdentifier ?? "",
            "sub_id": ""
            ])
    }
    
    // 设置 兜底Paywall。 当 AdaptyServer连接不畅且本地无缓存时，将使用后备paywall。
    func setFallbackPaywalls() {
        if let url = Bundle.main.url(forResource: "fallback_paywalls", withExtension: "json") {
            Adapty.setFallbackPaywalls(fileURL: url)
        }
    }
    
    func loadProfileData() {
        Adapty.getProfile { [weak self] result in
            self?.profile = try? result.get()
            self?.checkAndSendConvertEvent()
            self?.checkAndSendRenewEvent()
            self?.savePurchaseDate()
        }
    }
    
    public func checkActive() async throws -> Bool {
        let profile = try await Adapty.getProfile()
        self.profile = profile
        return profile.accessLevels[accessLevel]?.isActive ?? false
    }
}

extension AdaptyManager: AdaptyDelegate {
    // 监听 profile 的更新
    public func didLoadLatestProfile(_ profile: AdaptyProfile) {
        self.profile = profile
        self.updateProfileBlock?(profile, isActive, true)
    }
}

extension AdaptyManager {
    public enum NotiType: String {
        /// 开始试用
        case trialStarted = "trialStarted"
        /// 手动二次订阅（不包含自动续订）
        case subscriptionRenewed = "subscriptionRenewed"
        /// 试用转化会员
        case subscriptionConverted = "subscriptionConverted"
        /// 订阅状态可能发生改变
        case needUpdatePurchaseState = "needUpdatePurchaseState"
        /// 交易完成
        case purchaseCompleted = "purchaseCompleted"
        /// 首次购买
        case initialPurchase = "initialPurchase"
    }
    
    internal enum PurchasInfo: String {
        ///是否已经同步过订阅状态
        case syncPurchases = "syncPurchases"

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


extension NotificationCenter {

    fileprivate static func send(_ type: AdaptyManager.NotiType, _ object:Any? = nil, _ userInfo: [AnyHashable : Any]? = nil){
        NotificationCenter.default.post(name: NSNotification.Name(type.rawValue), object: object, userInfo: userInfo)
    }
}
//MARK: - 购买结果
extension AdaptyManager {
    /// 交易结果
    public struct PurchasedResult {
        public var isBuySucess: Bool /// 购买操作是否执行成功；
        public var isActive: Bool /// 是否处于订阅有效期；
        public var error: NSError? /// 购买过程中出现的错误；
        public var userCancel:Bool /// 是否是用户手动取消购买操作；
        public var firstDate:Date? /// 用户第一次使用的日期
        
        ///购买成功的交易id
        public var transactionIdentifier: String?
        ///购买成功的信息
        public var purchasedInfo: AdaptyPurchasedInfo?
        
        public init(isBuySucess: Bool, isActive: Bool, error: AdaptyError? = nil, userCancel: Bool, firstDate: Date? = nil) {
            self.isBuySucess = isBuySucess
            self.isActive = isActive
            if let e = error {
                self.error = NSError(
                    domain: AdaptyError.errorDomain,
                    code: e.errorCode,
                    userInfo: e.errorUserInfo
                )
            }
            self.userCancel = userCancel
            self.firstDate = firstDate
        }
    }
}
