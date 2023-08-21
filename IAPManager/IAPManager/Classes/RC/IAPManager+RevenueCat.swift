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

public final class IAPManager: NSObject, SubscriptionViewEventsProtocol {

    //开发时是否直接设置为会员，默认非会员
    public var debugCloseIap = false

    //开发时是否关闭断言， 默认不关闭
    public var debugCloseAssert = false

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

    //是否从试用期转化为正式会员
    public var isTrialConvert: Bool {
        return RCManager.shared.isTrialConvert
    }


    /// 初始化需要的配置
    public enum AccessKeys: String {
        ///RevenueCat控制台配置的identify
        case revenueCatIdentify
        /// RevenueCat控制台配置的publicKey
        case revenueCatPublicKey
    }

    /// 是否已经初始化配置
    private var isInitialized = false

    /// 外部传入的接口，当无法弹出superwall时的预置处理（比如各项目弹出内置paywall单独使用RevenueCat接口完成支付）
    private var errorHandle: ((_ err: Error?) -> Void)?

    /// 是否已经发送TrialStarted通知
    private var isTrialStarted = false
    /// events paywallSource 参数缓存
    private var paywallSource: PaywallSource?
    /// events userProperty 参数缓存
    private var userProperty: [String: Any] = [:]

    /// 老版本用户第一次配置revenue cat瞬间的订阅状态
    private var lastActiveState = false

    ///发送的事件平台
    fileprivate var eventsPlatforms: Set<Platform> = []
    
    ///发送的事件名字映射
    fileprivate var eventsMapTable: ((_ plat: Platform, _ eventName: String) -> String?)?
    
    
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
    public func config(block: ((_ accessConfigDict: inout [AccessKeys: String]) -> Set<Platform>),
                       completion: ((PublicError?) -> Void)? = nil,
                       isSandboxEnv: Bool = false,
                       _ lastSubscribeState: Bool = false) {
        var accessConfig = [AccessKeys: String]()

        eventsPlatforms = block(&accessConfig)

        if debugCloseAssert == false {
            assert(accessConfig.keys.count > 0, "IAPManager not config.")
            accessConfig.keys.forEach { key in
                assert(accessConfig[key]?.isEmpty == false, "\(key.rawValue) not config.")
            }
        }

        RCManager.shared.isSandbox = isSandboxEnv
        RCManager.shared.buildConfig { acInfo in
            acInfo.identify = accessConfig[.revenueCatIdentify] ?? ""
            acInfo.publicKey = accessConfig[.revenueCatPublicKey] ?? ""
        } completion: { error in
            completion?(error)
        }

        lastActiveState = lastSubscribeState

        isInitialized = true
        
        enableRevenueCatIDFA()
    }

    ///发送SDK内置的事件名字映射
    public func setupEventsMap(map: ((_ plat: Platform, _ eventName: String) -> String?)?) {
        eventsMapTable = map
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

    ///  获取产品信息
    /// - Parameters:
    ///   - offeringID: 外界传递的offeringID
    ///   - completion: 获取的Products callback
    public func getProducts(offeringID: String,
                            completion: ((_ products: [StoreProduct], _ error: PublicError?) -> Void)?) {
        RCManager.shared.getProducts(withOfferingID: offeringID, completion: completion)
    }

    /// 执行购买
    /// - Parameters:
    ///   - productID: 购买所需Product ID
    ///   - buyHandle: 点击paywall进行购买操作的callback
    public func purchase(designId: String,
                         paywallSource: PaywallSource,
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

                self.sendPaywallTrigerEvent(designId: designId,
                                            productIDs: [productID],
                                            paywallSource: paywallSource,
                                            eventsType: .purchase_completed)

                if self.isTrialStarted {
                    self.sendPaywallTrigerEvent(designId: designId,
                                                productIDs: [productID],
                                                paywallSource: paywallSource,
                                                eventsType: .trial_started)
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

//MARK: -- Parameters
extension FIREvents {
    public enum IAPManager_Revenue: String, CaseIterable, FIREventSendable {
        public static func eventNameMapping(platform: Platform) -> [FIREvents.IAPManager_Revenue : String]? {
            
            var res = [FIREvents.IAPManager_Revenue : String]()
            self.allCases.forEach { event in
                let name = IAPManager.shared.eventsMapTable?(platform, event.rawValue) ?? event.rawValue
                res[event] = name
            }
            
            return res
        }
        
        public var platforms: Set<Platform> {
            return IAPManager.shared.eventsPlatforms
        }
        
        /// A user has activated a free trial subscription
        case trial_started = "trial_started"
        /// When a user left the paywall without further payment actions
        case paywall_closed = "paywall_closed"
        /// When a user see the paywalls
        case paywall_viewed = "paywall_viewed"
        /// When a free-trial subscription is converted to a paid subscription
        case subscription_converted = "subscription_converted"
        /// When user renewed purchase
        case subscription_renewed = "subscription_renewed"
        /// When user purchase completed
        case purchase_completed = "purchase_completed"

        public var category: String {
            return "Revenue"
        }

        public enum Parameter: String, FIRParameterDataType, CaseIterable {
            case paywall_source = "paywall_source"
            case paywall_type = "paywall_type"
            case product_id = "product_id"
            case design_id = "design_id"

            public static let properties: [Self] = Self.allCases

            public static let propertieTypes: [Self: Any.Type] = [
                .paywall_source: String.self,
                .design_id: String.self,
                .paywall_type: String.self,
                .product_id: [String].self
            ]
        }
    }

    public enum IAPManager_Custom: String, FIREventSendable {
        
        public var platforms: Set<Platform> {
            return IAPManager.shared.eventsPlatforms
        }
        
        case restoreReceiptKVO = "MissingReceiptFile"

        public var category: String {
            return "Revenue"
        }

        public enum Parameter: String, FIRParameterDataType, CaseIterable {
            case subID = "subID"
            case device = "device"
            case space = "space"
            case isSubscribe = "isSubscribe"

            public static let properties: [Self] = Self.allCases

            public static let propertieTypes: [Self: Any.Type] = [
                .subID: String.self,
                .device: String.self,
                .space: String.self,
                .isSubscribe: String.self,
            ]
        }
    }

    /// 发送paywall事件
    public static func sendRevenueEvents(event: FIREvents.IAPManager_Revenue,
                                         param: [FIREvents.IAPManager_Revenue.Parameter: Any]? = nil) {
        FIREvents.sendEvents(event: event, param: param)
//        if event == .paywall_viewed {
//            UserPropertyManager.shared.onlyAddCount(.total_viewed_paywalls)
//        }
    }

    public static func sendCustomEvents(event: FIREvents.IAPManager_Custom,
                                         param: [FIREvents.IAPManager_Custom.Parameter: Any]? = nil) {
        FIREvents.sendEvents(event: event, param: param)
    }
}

extension Dictionary where Key == String {
    var revenueEventParams: [FIREvents.IAPManager_Revenue.Parameter: Any] {
        var res = [FIREvents.IAPManager_Revenue.Parameter: Any]()
        self.forEach { (k, v) in
            if let key = FIREvents.IAPManager_Revenue.Parameter(rawValue: k) {
                res[key] = v
            }
        }
        return res
    }
}

//MARK: -- Noti methods
extension IAPManager {
    @objc func TrialStarted(_ notification: NSNotification) {
        if let dict = notification.userInfo as NSDictionary? {
            if let productID = dict["product_id"] as? String {
                isTrialStarted = true
            }
        }
    }

    @objc func sendSubscriptionRenewedEvent(_ notification: NSNotification) {
        if let dict = notification.userInfo as NSDictionary? {
            if let productID = dict["product_id"] as? String {
                sendSubscriptionEvent(productID: productID, eventsType: .subscription_renewed)
            }
        }
    }

    @objc func sendSubscriptionConvertedEvent(_ notification: NSNotification) {
        if let dict = notification.userInfo as NSDictionary? {
            if let productID = dict["product_id"] as? String {
                sendSubscriptionEvent(productID: productID, eventsType: .subscription_converted)
            }
        }
    }
}

