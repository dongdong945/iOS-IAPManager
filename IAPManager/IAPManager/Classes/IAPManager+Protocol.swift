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
    func sendPaywallTrigerEvent(designId: String,
                                productIDs: [String],
                                paywallSource: IAPManager.PaywallSource?,
                                eventsType: FIREvents.IAPManager_Revenue)

    func sendSubscriptionEvent(productID: String, eventsType: FIREvents.IAPManager_Revenue)
}

extension SubscriptionViewEventsProtocol {
    public func sendPaywallTrigerEvent(designId: String,
                                productIDs: [String],
                                paywallSource: IAPManager.PaywallSource?,
                                eventsType: FIREvents.IAPManager_Revenue) {

        let products = productIDs.compactMap{ $0.components(separatedBy: ".").last }.joined(separator: ",")

        let eventModel = IAPManager.EventRevenueModel(paywallSource: paywallSource,
                                                      paywallType: paywallSource?.paywallType ?? "",
                                                      productID: products,
                                                      designId: designId)
        let params = IAPManager.getRevenueEvent(model: eventModel).revenueEventParams
        FIREvents.sendRevenueEvents(event: eventsType, param: params)
    }

    public func sendSubscriptionEvent(productID: String, eventsType: FIREvents.IAPManager_Revenue) {
        var params = [FIREvents.IAPManager_Revenue.Parameter: Any]()
        if let productIdsSuffix = productID.components(separatedBy: ".").last {
            params[.product_id] = productIdsSuffix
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

    //MARK: -- Events 相关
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

    //MARK: -- EventModel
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

    //MARK: -- Noti methods

    @objc func sendSubscriptionRenewedEvent(_ notification: NSNotification) {
        if let dict = notification.userInfo as NSDictionary? {
            if let productID = dict["product_id"] as? String {
                sendSubscriptionEvent(productID: productID, eventsType: .subscription_renewed)
            }
        }
    }

}
//MARK: -- Parameters
extension FIREvents {
    public enum IAPManager_Revenue: String, FIREventSendable {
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

            case activated_time = "activated_time"
            case expired_time   = "expired_time"
            case transaction_id = "transaction_id"
            case sub_id         = "sub_id"
            
            public static let properties: [Self] = Self.allCases

            public static let propertieTypes: [Self: Any.Type] = [
                .paywall_source: String.self,
                .design_id: String.self,
                .paywall_type: String.self,
                .product_id: String.self,
                .product_price: Double.self,
                .launch_type: String.self,
                .activated_time: String.self,
                .expired_time: String.self,
                .transaction_id: String.self,
                .sub_id: String.self
            ]
        }
    }

    public enum IAPManager_Custom: String, FIREventSendable {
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

            public static let propertieTypes: [Self: Any.Type] = [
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
        FIREvents.sendEvents(event: event, param: param)
    }

    public static func sendCustomEvents(event: FIREvents.IAPManager_Custom,
                                         param: [FIREvents.IAPManager_Custom.Parameter: Any]? = nil) {
        FIREvents.sendEvents(event: event, param: param)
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
        paywallType: String) {
            let eventModel = IAPManager.EventRevenueModel(
                paywallSource: paywallSource,
                paywallType: paywallType,
                productID: param.product_id,
                designId: designId
            )
            let dict = param.appendTrail(param: eventModel).revenueEventParams
            FIREvents.sendRevenueEvents(event: .trial_started, param: dict)
            self.trialInfo = nil
    }
    /// 发送trialConvert事件
    func sendTrialConvertEvent(product_id: String, sub_id: String) {
        guard let pid = product_id.components(separatedBy: ".").last else {
            return
        }
        FIREvents.sendRevenueEvents(event: .subscription_converted, param: [
            .product_id: pid,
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
        return res
    }
}
