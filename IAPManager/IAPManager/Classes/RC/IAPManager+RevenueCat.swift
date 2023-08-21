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

//MARK: - Events 相关
extension IAPManager {
    func getDevice() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineMirror = Mirror(reflecting: systemInfo.machine)
        return machineMirror.children.reduce("") { identifier, element in
            guard let value = element.value as? Int8, value != 0 else { return identifier }
            return identifier + String(UnicodeScalar(UInt8(value)))
        }
    }

    func getSpace() -> String {
        func unitFormatter(_ bytes: Int64, _ showUnit: ByteCountFormatter.Units, _ showStyle: ByteCountFormatter.CountStyle, _ isShowUnit: Bool = false) -> String {
            let formatter = ByteCountFormatter()
            formatter.allowedUnits = showUnit //返回字符串的显示单位
            formatter.countStyle = showStyle  //返回字符串的计算单位,1000进制（file或decimal）或者1024进制（binary）
            formatter.includesUnit = isShowUnit
            return formatter.string(fromByteCount: bytes) as String
        }

        var totalSpaceInBytes: Int64 = 0
        if let space = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())[FileAttributeKey.systemSize] as? Int64 {
            totalSpaceInBytes = space ?? 0
        }

        var freeSpaceInBytes: Int64 = 0
        if let space = try? URL(fileURLWithPath: NSHomeDirectory() as String).resourceValues(forKeys: [URLResourceKey.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage {
            freeSpaceInBytes = space ?? 0
        }

        let totalSpaceStr = unitFormatter(totalSpaceInBytes, .useMB, .decimal, true)
        let freeSpaceStr = unitFormatter(freeSpaceInBytes, .useMB, .decimal, true)

        return  "free \(freeSpaceStr)" + " / " + "total \(totalSpaceStr)"
    }

    /// 弹出Superwall的页面类型
    public enum PaywallSource {
        case onboarding
        case settings
        case lockedWorkout
        case lockedMusic
        case customWorkoutLimit
        case promo
        case onloading
        case dedicate
        case lockedProgram

        ///外部传入
        case other(name: String)

        public var sourceName: String {
            switch self {
            case .onboarding: return "onboarding"
            case .settings: return "settings"
            case .lockedWorkout: return "locked workout"
            case .lockedMusic: return "locked music"
            case .customWorkoutLimit: return "custom workout limit"
            case .promo: return "promo"
            case .onloading: return "onloading"
            case .dedicate: return "dedicate"
            case .lockedProgram: return "locked program"
            case .other(let name): return name
            }
        }

        public var paywallType: String {
            switch self {
            case .onboarding: return "onboarding"
            case .dedicate: return "dedicated"
            default: return "standard"
            }
        }
    }


    ///  获取events的参数
    /// - Parameters:
    ///   - params: 默认已添加的参数类型
    ///   - addParams: 待添加的参数类型
    ///   - model: 传入的参数数据模型，包含所有events参数
    /// - Returns: events参数字典
    public static func getRevenueEvent(params: [FIREvents.IAPManager_Revenue.Parameter] = [.paywall_source,
                                                                         .paywall_type,
                                                                         .product_id,
                                                                         .design_id],
                                addParams: [FIREvents.IAPManager_Revenue.Parameter] = [],
                                model: EventRevenueModel) -> [String: Any] {
        var dict: [String: Any] = [:]
        for param in params {
            switch param {
            case .paywall_source: dict[param.rawValue] = model.paywallSource?.sourceName ?? ""
            case .paywall_type: dict[param.rawValue] = model.paywallType
            case .product_id:
                if let productIdsSuffix = model.productID.components(separatedBy: ".").last {
                    dict[param.rawValue] = productIdsSuffix
                }
            case .design_id: dict[param.rawValue] = model.designId
            default: break
            }
        }

        for addParam in addParams {
            switch addParam {
            case .product_price: dict[addParam.rawValue] = IAPManager.shared.getSubscriptionPrice(productID: model.productID).num
            case .launch_type: dict[addParam.rawValue] = "launch_type"
            default: break
            }
        }

        return dict
    }

    ///  获取平均价格
    /// - Parameters:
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
            case product_price = "product_price"
            case launch_type = "launch_type"

            public static let properties: [Self] = Self.allCases

            public static let propertieTypes: [Self: Any.Type] = [
                .paywall_source: String.self,
                .design_id: String.self,
                .paywall_type: String.self,
                .product_id: String.self,
                .product_price: Double.self,
                .launch_type: String.self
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

//MARK: -- EventModel
extension IAPManager {
    public class EventRevenueModel {
        var paywallSource: IAPManager.PaywallSource?
        var paywallType = ""
        var productID = ""
        var designId = ""

        public init(paywallSource: IAPManager.PaywallSource?, paywallType: String, productID: String, designId: String) {
            self.paywallSource = paywallSource
            self.paywallType = paywallType
            self.productID = productID
            self.designId = designId
        }

        init() { }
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

