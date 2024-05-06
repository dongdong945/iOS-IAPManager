//
//  IAPManager+Protocol.swift
//  IAPManager
//
//  Created by maning on 2023/3/29.
//

import Foundation
import FIREvents
import RC
import RevenueCat
//TODO: - ⚠️注意：该文件为通用文件，考虑到某些项目不使用superwall，因此设计使用superwall的接口都不能写在该文件中。

//MARK: - 订阅通用协议
public protocol SubscriptionCommonProtocol {
    //开发时是否直接设置为会员，默认非会员
    var debugCloseIap: Bool { get set }

    //开发时是否关闭断言， 默认不关闭
    var debugCloseAssert: Bool { get set }
    
    /// 接收到TrialStarted通知
    var trialInfo: SubscriptionTrial? { get set }
    
    //是否自动续订
    var isRenew: Bool { get }

    //是否处于订阅试用期
    var isTrial: Bool { get }

    //是否处于订阅有效期
    var isActive: Bool { get }
}

//MARK: - 订阅Events相关协议
public protocol SubscriptionViewEventsProtocol {
    func sendPaywallTrigerEvent(
        designId: String,
        productIDs: [String],
        paywallSource: IAPManager.PaywallSource?,
        paywallType: IAPManager.PaywallType?,
        eventsType: FIREvents.IAPManager_Revenue
    )

    func sendSubscriptionEvent(productID: String, eventsType: FIREvents.IAPManager_Revenue)
}

extension SubscriptionViewEventsProtocol {
    public func sendPaywallTrigerEvent(
        designId: String,
        productIDs: [String],
        paywallSource: IAPManager.PaywallSource?,
        paywallType: IAPManager.PaywallType?,
        eventsType: FIREvents.IAPManager_Revenue
    ) {

        let products = productIDs.compactMap{ $0.components(separatedBy: ".").last }

        let eventModel = IAPManager.EventRevenueModel(
            paywallSource: paywallSource,
            paywallType: paywallType,
            productIDs: products,
            designId: designId)
        let params = IAPManager.getRevenueEvent(model: eventModel).revenueEventParams
        //TODO: 额外事件处理
        FIREvents.sendRevenueEvents(event: eventsType, param: params)
        switch eventsType {
            case .purchase_completed:
                FIREvents.setIAPUserProperty(name: .purchase_from, value: params[.paywall_source])
            default:
                break
        }
        if paywallSource == .onboarding {
            switch eventsType {
            case .trial_started:
                FIREvents.sendRevenueEvents(event: .ob_paywall_trialed, param: params)
            case .paywall_viewed:
                FIREvents.sendRevenueEvents(event: .ob_paywall_viewed, param: params)
            case .purchase_completed:
                FIREvents.sendRevenueEvents(event: .ob_paywall_purchased, param: params)
            case .purchase_continued:
                FIREvents.sendRevenueEvents(event: .ob_paywall_continued, param: params)
            default:
                break
            }
        }
    }

    public func sendSubscriptionEvent(productID: String, eventsType: FIREvents.IAPManager_Revenue) {
        var params = [FIREvents.IAPManager_Revenue.Parameter: Any]()
        if let productIdsSuffix = productID.components(separatedBy: ".").last {
            params[.product_id] = [productIdsSuffix]
            FIREvents.sendRevenueEvents(event: eventsType, param: params)
        }
    }
}

//MARK: - 不论是否使用Superwall都需提供的接口
extension IAPManager {
    /// 获取产品信息
    /// - Parameter productID: 外界传递的offeringID
    /// - Returns: 获取的Product
    public func getProduct(productID: String) -> RevenueCat.StoreProduct? {
        return RCManager.shared.getProduct(productID: productID)
    }

    ///  获取产品信息
    /// - Parameters:
    ///   - offeringID: 外界传递的offeringID
    ///   - completion: 获取的Products callback
    public func getProducts(offeringID: String, completion: RCProductsBlock?) {
        RCManager.shared.getProducts(withOfferingID: offeringID, completion: completion)
    }

    //MARK: -- Noti methods

    @objc func sendSubscriptionRenewedEvent(_ notification: NSNotification) {
        if let dict = notification.userInfo as NSDictionary? {
            if let productID = dict["product_id"] as? String {
                sendSubscriptionEvent(productID: productID, eventsType: .subscription_renewed)
            }
        }
    }

}

//MARK: - trail convert
public struct SubscriptionTrial {
    fileprivate let product_id     : String
    fileprivate let activated_time : String
    fileprivate let expired_time   : String
    fileprivate let transaction_id : String
    fileprivate let sub_id         : String
    
    init?(noti: Notification) {
        guard let info = noti.userInfo,
              let p1 = info["product_id"] as? String,
              let p2 = info["activated_time"] as? String,
              let p3 = info["expired_time"] as? String,
              let p4 = info["transaction_id"] as? String,
              let p5 = info["sub_id"] as? String else {
            return nil
        }
        product_id     = p1
        activated_time = p2
        expired_time   = p3
        transaction_id = p4
        sub_id         = p5
    }
    
    func appendTrail(param: IAPManager.EventRevenueModel) -> [String: Any] {
        var dict = IAPManager.getRevenueEvent(model: param)
        dict["activated_time"] = activated_time
        dict["expired_time"] = expired_time
        dict["transaction_id"] = transaction_id
        dict["sub_id"] = sub_id
        return dict
    }
}

extension IAPManager {
    
    @objc func TrialStarted(_ notification: Notification) {
        trialInfo = .init(noti: notification)
    }
    
    @objc func sendSubscriptionConvertedEvent(_ notification: Notification) {
        if let dict = notification.userInfo,
           let productID = dict["product_id"] as? String,
           let sub_id = dict["sub_id"] as? String {
            sendTrialConvertEvent(product_id: productID, sub_id: sub_id)
        }
    }
    
    /// 发送trialStarted事件
    func sendTrialStartedEvent(
        _ param: SubscriptionTrial,
        designId: String,
        paywallSource: IAPManager.PaywallSource?,
        paywallType: IAPManager.PaywallType?) {
            let eventModel = IAPManager.EventRevenueModel(
                paywallSource: paywallSource,
                paywallType: paywallType,
                productIDs: [param.product_id],
                designId: designId
            )
            let dict = param.appendTrail(param: eventModel).revenueEventParams
            FIREvents.sendRevenueEvents(event: .trial_started, param: dict)
            FIREvents.setIAPUserProperty(name: .trial_from, value: dict[.paywall_source])
            if paywallSource == .onboarding {
                FIREvents.sendRevenueEvents(event: .ob_paywall_trialed, param: dict)
            }
            self.trialInfo = nil
    }
    /// 发送trialConvert事件
    func sendTrialConvertEvent(product_id: String, sub_id: String) {
        guard let pid = product_id.components(separatedBy: ".").last else {
            return
        }
        FIREvents.sendRevenueEvents(event: .subscription_converted, param: [
            .product_id: [pid],
            .sub_id: sub_id
        ])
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
        ///给空的paywall_source指定默认值
        if let s = res[.paywall_source] as? String, s.isEmpty {
            res[.paywall_source] = "app_launch"
        }
        ///给空的paywall_type指定默认值
        if let s = res[.paywall_type] as? String, s.isEmpty {
            res[.paywall_type] = "standard"
        }
        
        return res
    }
}

//MARK: -- EventModel
extension IAPManager {
    public class EventRevenueModel {
        var paywallSource: IAPManager.PaywallSource?
        var paywallType: IAPManager.PaywallType?
        var productIDs: [String] = []
        var designId = ""
        
        public init(paywallSource: IAPManager.PaywallSource?, paywallType: IAPManager.PaywallType?, productIDs: [String], designId: String) {
            self.paywallSource = paywallSource
            self.paywallType = paywallType
            self.productIDs = productIDs
            self.designId = designId
        }
        
        init() { }
    }
    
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
    
    /// 弹出Superwall的页面来源
    public enum PaywallSource: Equatable {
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
    
    /// 弹出Paywall的页面类型
    public enum PaywallType: Equatable {
        case onboarding
        case dedicate
        case standard
        
        case other(name: String)
        
        var type: String {
            switch self {
                case .onboarding      : return "onboarding"
                case .dedicate        : return "dedicated"
                case .standard        : return "standard"
                case .other(let name) : return name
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
                                       model: EventRevenueModel) -> [String: Any] {
        var dict: [String: Any] = [:]
        for param in params {
            switch param {
                case .paywall_source: dict[param.rawValue] = model.paywallSource?.sourceName ?? ""
                case .paywall_type: dict[param.rawValue] = model.paywallType?.type ?? ""
                case .product_id: dict[param.rawValue] = model.productIDs
                case .design_id: dict[param.rawValue] = model.designId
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

extension IAPManager {
    
    public func login(uid: String, completion: ((Bool) -> Void)?) {
        RCManager.shared.login(uid: uid, completion: completion)
    }
    
    public func logout(completion: ((Bool) -> Void)?) {
        RCManager.shared.logout(completion: completion)
    }
}

//MARK: -- Parameters
extension FIREvents {
    
    static func setIAPUserProperty(name: FIREvents.IAPManager_CommonProperty, value: Any?) {
        FIREvents.setUserProperty(name: name, value: value)
    }
    
    public enum IAPManager_CommonProperty: String, FIRUserPropertySendable {
        
        public static var propertiesTypes: [FIREvents.IAPManager_CommonProperty : Any.Type] = [
            .trial_from: String.self,
            .purchase_from: String.self
        ]
        
        public var platforms: Set<Platform> {
            return IAPManager.shared.eventsPlatforms
        }
        
        case trial_from
        case purchase_from
    }
    
    public enum IAPManager_Revenue: String, CaseIterable, FIREventSendable {
        
        public static func eventNameMapping(platform: Platform) -> [FIREvents.IAPManager_Revenue : String]? {
            if [Platform.mixPanel, Platform.statsig].contains(platform) {
                return [
                    .paywall_viewed: "Paywall Viewed",
                    .trial_started: "Paywall Trialed",
                    .purchase_completed: "Paywall Purchased",
                    .purchase_continued: "Paywall Continued",
                    .subscription_converted: "Subscription Converted",
                    .subscription_renewed: "Subscription Renewed",
                ]
            }

            return nil
        }
        
        public var platforms: Set<Platform> {
            switch self {
            case .paywall_closed:
                // paywall_closed只给Firebase发
                return IAPManager.shared.eventsPlatforms.intersection([.firebase])
            case .ob_paywall_trialed, .ob_paywall_viewed, .ob_paywall_continued, .ob_paywall_purchased:
                // ob开头的只给 MixPanel 和 Statsig 发
                return IAPManager.shared.eventsPlatforms.intersection([.mixPanel, .statsig])
            default:
                return IAPManager.shared.eventsPlatforms
            }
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
        /// When user start purchase
        case purchase_continued = "purchase_continued"

        case ob_paywall_viewed = "OB Paywall Viewed"

        case ob_paywall_trialed = "OB Paywall Trialed"

        case ob_paywall_continued = "OB Paywall Continued"

        case ob_paywall_purchased = "OB Paywall Purchased"
        
        public var category: String {
            return "Revenue"
        }

        public enum Parameter: String, FIRParameterDataType, CaseIterable {
            case paywall_source = "paywall_source"
            case paywall_type = "paywall_type"
            case product_id = "product_id"
            case design_id = "design_id"

            case activated_time = "activated_time"
            case expired_time   = "expired_time"
            case transaction_id = "transaction_id"
            case sub_id         = "sub_id"
            
            public static let properties: [Self] = Self.allCases

            public static let propertiesTypes: [Self: Any.Type] = [
                .paywall_source: String.self,
                .design_id: String.self,
                .paywall_type: String.self,
                .product_id: [String].self,
                .activated_time: String.self,
                .expired_time: String.self,
                .transaction_id: String.self,
                .sub_id: String.self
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
            case error = "error"
            case code = "code"
            public static let properties: [Self] = Self.allCases

            public static let propertiesTypes: [Self: Any.Type] = [
                .subID: String.self,
                .device: String.self,
                .space: String.self,
                .isSubscribe: Bool.self,
                .error: String.self,
                .code: Int.self
            ]
        }
    }

    /// 发送paywall事件
    public static func sendRevenueEvents(event: FIREvents.IAPManager_Revenue,
                                         param: [FIREvents.IAPManager_Revenue.Parameter: Any]? = nil) {
        var dict = param
        switch event {
            case .ob_paywall_viewed, .ob_paywall_trialed, .ob_paywall_continued, .ob_paywall_purchased:
                dict?.removeValue(forKey: .paywall_source)
                dict?.removeValue(forKey: .paywall_type)
            default:
                break
        }
        FIREvents.sendEvents(event: event, param: dict)
//        if event == .paywall_viewed {
//            UserPropertyManager.shared.onlyAddCount(.total_viewed_paywalls)
//        }
    }

    public static func sendCustomEvents(event: FIREvents.IAPManager_Custom,
                                         param: [FIREvents.IAPManager_Custom.Parameter: Any]? = nil) {
        FIREvents.sendEvents(event: event, param: param)
    }
}
