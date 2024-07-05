//
//  IAPManager+RevenueCat.swift
//  IAPManager
//
//  Created by maning on 2023/4/3.
//

import Foundation
import StoreKit
import FIREvents
import RC
import RevenueCat
import AppTrackingTransparency
import AdSupport

public final class IAPManager: NSObject, SubscriptionCommonProtocol, SubscriptionViewEventsProtocol {

    //开发时是否直接设置为会员，默认非会员
    public var debugCloseIap = false

    /// 接收到TrialStarted通知
    public var trialInfo: SubscriptionTrial?
    
    public static let shared = IAPManager()

    //是否自动续订
    public var isRenew: Bool {
        return RCManager.shared.isRenew
    }

    //是否处于订阅试用期
    public var isTrial: Bool {
        return RCManager.shared.isTrial
    }

    //是否处于订阅有效期
    public var isActive: Bool {
        return debugCloseIap ? true : RCManager.shared.isActive
    }

    /// 初始化需要的配置
    public enum AccessKeys: String {
        ///RevenueCat控制台配置的identify
        case revenueCatIdentify
        ///RevenueCat控制台配置的stripe Entitlement identify
        case revenueCatStripeIdentify
        /// RevenueCat控制台配置的publicKey
        case revenueCatPublicKey
        /// RevenueCat初始化的userID
        case revenueCatUserID
    }

    /// 是否已经初始化配置
    private var isInitialized = false

    /// 外部传入的接口，当无法弹出superwall时的预置处理（比如各项目弹出内置paywall单独使用RevenueCat接口完成支付）
    private var errorHandle: ((_ err: Error?) -> Void)?
    /// events paywallSource 参数缓存
    private var paywallSource: PaywallSource?
    /// events paywallType参数
    private var paywallType: PaywallType?
    /// events userProperty 参数缓存
    private var userProperty: [String: Any] = [:]

    /// 老版本用户第一次配置revenue cat瞬间的订阅状态
    private(set) var lastActiveState = false

    ///发送的事件平台
    private(set) var eventsPlatforms: Set<Platform> = []
    
    public override init() {
        super.init()

        NotificationCenter.add(self, #selector(TrialStarted), .trialStarted, nil)
        NotificationCenter.add(self, #selector(sendSubscriptionRenewedEvent), .subscriptionRenewed, nil)
        NotificationCenter.add(self, #selector(sendSubscriptionConvertedEvent), .subscriptionConverted, nil)
    }

    /// 优先级最高的基础配置，初始化时必须优先调用
    /// - Parameters:
    ///   - block: 各自的配置信息，必须实现
    ///   - completion: 配置时可能出现的RevenueCat出错信息
    public func config(platforms: Set<Platform> = [.firebase], block: ((_ accessConfigDict: inout [AccessKeys: String]) -> Void),
                       completion: ((PublicError?) -> Void)? = nil,
                       isSandboxEnv: Bool = false,
                       _ lastSubscribeState: Bool = false) {
        var accessConfig = [AccessKeys: String]()
        eventsPlatforms = platforms
        block(&accessConfig)

        RCManager.shared.isSandbox = isSandboxEnv
        RCManager.shared.buildConfig { acInfo in
            acInfo.identify = accessConfig[.revenueCatIdentify] ?? ""
            acInfo.stripe_identify = accessConfig[.revenueCatStripeIdentify]
            acInfo.publicKey = accessConfig[.revenueCatPublicKey] ?? ""
            acInfo.userID = accessConfig[.revenueCatUserID]
        } completion: { error in
            completion?(error)
        }

        lastActiveState = lastSubscribeState

        isInitialized = true
        
        enableRevenueCatIDFA()
    }
    
    ///开启RC的 idfa
    private func enableRevenueCatIDFA() {
        if #available(iOS 14, *) {
            if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
                ATTrackingManager.requestTrackingAuthorization { status in
                    // 不管最终授权状态如何，直接设置属性
                    Purchases.shared.attribution.setAttributes([
                        "$idfa": ASIdentifierManager.shared().advertisingIdentifier.uuidString
                    ])
                    if #available(iOS 14.3, *) {
                        Purchases.shared.attribution.enableAdServicesAttributionTokenCollection()
                    } else {
                        // Fallback on earlier versions
                    }
                    Purchases.shared.attribution.collectDeviceIdentifiers()
                }
            } else {
                // 不管最终授权状态如何，直接设置属性
                Purchases.shared.attribution.setAttributes([
                    "$idfa": ASIdentifierManager.shared().advertisingIdentifier.uuidString
                ])
                if #available(iOS 14.3, *) {
                    Purchases.shared.attribution.enableAdServicesAttributionTokenCollection()
                } else {
                    // Fallback on earlier versions
                }
                Purchases.shared.attribution.collectDeviceIdentifiers()
            }
        } else {
            Purchases.shared.attribution.setAttributes([
                "$idfa": ASIdentifierManager.shared().advertisingIdentifier.uuidString
            ])
            Purchases.shared.attribution.collectDeviceIdentifiers()
        }

    }
}

//MARK: - Only RevenueCat
extension IAPManager {

    /// 执行购买
    /// - Parameters:
    ///   - productID: 购买所需Product ID
    ///   - buyHandle: 点击paywall进行购买操作的callback
    public func purchase(designId: String,
                         paywallSource: PaywallSource,
                         paywallType: PaywallType,
                         productID: String,
                         buyHandle: ((_ result: PurchaseResult) -> ())? = nil) {
        guard Purchases.isConfigured else {
            let result = PurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
            buyHandle?(result)
            return
        }

        RCManager.shared.purchases(productID: productID) { [weak self] result in
            buyHandle?(result)

            if result.isBuySucess || result.isActive {
                guard let self = self else { return }

                self.sendPaywallTrigerEvent(
                    designId: designId,
                    productIDs: [productID],
                    paywallSource: paywallSource,
                    paywallType: paywallType,
                    eventsType: .purchase_completed
                )

                if let info = self.trialInfo {
                    self.sendTrialStartedEvent(info, designId: designId, paywallSource: paywallSource, paywallType: paywallType)
                }
            }
        }
    }

    /// 执行购买
    /// - Parameters:
    ///   - paywallSource: paywall弹出节点
    ///   - paywallType: paywall类型
    ///   - package: 购买所需package
    ///   - buyHandle: 点击paywall进行购买操作的callback
    public func purchase(designId: String,
                         paywallSource: PaywallSource,
                         paywallType: PaywallType,
                         package: Package,
                         buyHandle: ((_ result: RC.PurchaseResult) -> ())? = nil) {
        guard Purchases.isConfigured else {
            let result = RC.PurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
            buyHandle?(result)
            return
        }

        let productID = package.storeProduct.productIdentifier

        self.sendPaywallTrigerEvent(designId: designId,
                                    productIDs: [productID],
                                    paywallSource: paywallSource,
                                    paywallType: paywallType,
                                    eventsType: .purchase_continued)

        RCManager.shared.purchases(package: package) { [weak self] result in
            buyHandle?(result)

            if result.isBuySucess || result.isActive {
                guard let self = self else { return }

                self.sendPaywallTrigerEvent(designId: designId,
                                            productIDs: [productID],
                                            paywallSource: paywallSource,
                                            paywallType: paywallType,
                                            eventsType: .purchase_completed)
                if let info = self.trialInfo {
                    self.sendTrialStartedEvent(info, designId: designId, paywallSource: paywallSource, paywallType: paywallType)
                }
            }
        }
    }

    ///  执行恢复购买
    /// - Parameter restoreHandle: 点击paywall进行恢复购买操作的callback
    /// - Returns: IAPManager实例
    @discardableResult
    public func doRestore(handle: ((_ result: PurchaseResult) -> ())? = nil) {
        guard Purchases.isConfigured else {
            let result = PurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
            handle?(result)
            return
        }

        if let receiptURL = Bundle.main.appStoreReceiptURL {
            RCManager.shared.restore { result in
                handle?(result)
            }
        }else {
            let result = PurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 9) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
            handle?(result)

            var params = [FIREvents.IAPManager_Custom.Parameter : Any]()
            params[.subID] = Purchases.shared.appUserID.replacingOccurrences(of: "$RCAnonymousID:", with: "")
            params[.device] = getDevice()
            params[.space] = getSpace()
            params[.isSubscribe] = lastActiveState
            FIREvents.sendCustomEvents(event: .restoreReceiptKVO, param: params)
        }
    }
    /// 获取指定offer的产品列表
    ///   - offeringID: 外界传递的offeringID
    ///   - completion: 获取的Products callback
    public func getProducts(offeringID: String, completion: RCProductsBlock?) {
        RCManager.shared.getProducts(withOfferingID: offeringID, completion: completion)
    }
    /// 获取产品信息
    /// - Parameter productID: 外界传递的offeringID
    /// - Returns: 获取的Product
    public func getProduct(productID: String) -> RevenueCat.StoreProduct? {
        return RCManager.shared.getProduct(productID: productID)
    }
    ///   - productID: 购买的产品ID
    ///   - per: 对应的平均数。以年平均价格为例，平均数对应周，就是52周。 平均数对应月，就是12月
    /// - Returns: 平均价格字符串
    public func getAveragePrice(productID: String, per: Float) -> String {
        return RCManager.shared.getAveragePrice(pruductID: productID, per: per)
    }
    /// 获取订阅价格
    /// - Parameter productID: 购买的产品ID
    /// - Returns: 产品价格信息，类型是Double和String构成的元祖，即既包含价格的纯数字，也包含字符串
    public func getSubscriptionPrice(productID: String) -> (num: Double, str: String) {
        return RCManager.shared.getSubscriptionPrice(productId: productID)
    }
    
    /// 获取免费试用天数
    /// - Parameter productId: 订阅类型的产品ID
    /// - Returns: 免费试用天数
    public func getFreeTrailDayCount(productId: String) -> Int {
        return RCManager.shared.getFreeTrailDayCount(productId: productId)
    }
    
    public func login(uid: String, completion: ((Bool) -> Void)?) {
        RCManager.shared.login(uid: uid, completion: completion)
    }
    
    public func logout(completion: ((Bool) -> Void)?) {
        RCManager.shared.logout(completion: completion)
    }
}

