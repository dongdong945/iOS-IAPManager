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

    //开发时是否关闭断言， 默认不关闭
    public var debugCloseAssert = false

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
    private var lastActiveState = false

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

        if debugCloseAssert == false {
            assert(accessConfig.keys.count > 0, "IAPManager not config.")
            accessConfig.keys.forEach { key in
                assert(accessConfig[key]?.isEmpty == false, "\(key.rawValue) not config.")
            }
        }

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
    
    private static func topViewController(controller: UIViewController? = UIApplication.shared.delegate?.window??.rootViewController) -> UIViewController? {
        if let navigationController = controller as? UINavigationController {
            return topViewController(controller: navigationController.visibleViewController)
        }
        if let tabController = controller as? UITabBarController {
            if let selected = tabController.selectedViewController {
                return topViewController(controller: selected)
            }
        }
        if let presented = controller?.presentedViewController {
            return topViewController(controller: presented)
        }
        return controller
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
}

