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

        let products = productIDs.compactMap{ $0.components(separatedBy: ".").last }

        let eventModel = IAPManager.EventRevenueModel(paywallSource: paywallSource,
                                                      paywallType: paywallSource?.paywallType ?? "",
                                                      productIDs: products,
                                                      designId: designId)
        let params = IAPManager.getRevenueEvent(model: eventModel).revenueEventParams
        FIREvents.sendRevenueEvents(event: eventsType, param: params)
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
}

//MARK: -- EventModel
extension IAPManager {
    public class EventRevenueModel {
        var paywallSource: IAPManager.PaywallSource?
        var paywallType = ""
        var productIDs: [String] = []
        var designId = ""
        
        public init(paywallSource: IAPManager.PaywallSource?, paywallType: String, productIDs: [String], designId: String) {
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
                                       model: EventRevenueModel) -> [String: Any] {
        var dict: [String: Any] = [:]
        for param in params {
            switch param {
                case .paywall_source: dict[param.rawValue] = model.paywallSource?.sourceName ?? ""
                case .paywall_type: dict[param.rawValue] = model.paywallType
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
