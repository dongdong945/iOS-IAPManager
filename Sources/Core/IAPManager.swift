//
//  IAPManager.swift
//  OOG104
//
//  Created by maning on 2023/1/5.
//  Copyright © 2023 maning. All rights reserved.
//

import Foundation
import StoreKit
import FIREvents


public final class IAPManager {

#if DEBUG
    //开发时是否直接设置为会员，默认非会员
    public var debugCloseIap = false
#endif
    
    private static var SDKPlatform: IAPPurchaseSDK = .empty
    /// 是否已经初始化配置
    private static var isInitialized = false
    
    /// 接收到TrialStarted通知
    internal var trialInfo: SubscriptionTrial?
        
    private static var singleInstance = IAPManager()
    
    public static var shared: IAPManager {
        assert(isInitialized, "没有初始化")
        return singleInstance
    }

    ///获取通知
    public static var notificationCenter: any IAPNotification.Type {
        return SDKPlatform.sdk.iapNotificationType
    }
    
    //是否自动续订
    public var isRenew: Bool {
        return purchaseWrapper.isRenew
    }

    //是否处于订阅试用期
    public var isTrial: Bool {
        return purchaseWrapper.isTrial
    }

    //是否处于订阅有效期
    public var isActive: Bool {
        #if DEBUG
        return debugCloseIap ? true : purchaseWrapper.isActive
        #else
        return purchaseWrapper.isActive
        #endif
    }
    
    /// 用户的订阅平台ID
    public var iapSubID: String? {
        return purchaseWrapper.iapSubID
    }
    
    /// IAPManager SDK 初始化配置参数
    private(set) var iapSDKParams: any IAPConfigInit = IAPManagerConfig()
    /// 监听网络状态变化后再次缓存配置
    private var hasReloaded: NetworkDetection.ListenerIdentifier?

    /// 老版本用户第一次配置revenue cat瞬间的订阅状态
    private var lastActiveState = false

    ///发送的事件平台
    private(set) var eventsPlatforms: Set<Platform> = []
    
    private lazy var purchaseWrapper = Self.SDKPlatform.platform
    
    private var offerMap = [String: IAPOfferOrPaywall]()
    
    private var productsMap = [String: [IAPProduct]]()
    
    private init() {

        let T = Self.notificationCenter
        NotificationCenter.add(observer: self, selector: #selector(TrialStarted), noti: T.trialStarted)
        NotificationCenter.add(observer: self, selector: #selector(sendSubscriptionRenewedEvent), noti: T.subscriptionRenewed)
        NotificationCenter.add(observer: self, selector: #selector(sendSubscriptionConvertedEvent), noti: T.subscriptionConverted)
    
    }

    /// 优先级最高的基础配置，初始化时必须优先调用
    /// - Parameters:
    ///   - sdk: 主工程指定
    ///   - block: 各自的配置信息，必须实现
    ///   - completion: 配置完成的回调
    public static func config(
        sdk: IAPPurchaseSDK,
        platforms: Set<Platform> = [.firebase],
        param: (_ iapConfig: inout IAPConfigInit) -> Void,
        completion: ((Error?) -> Void)? = nil,
        lastSubscribeState: Bool = false
    ) {
        
        SDKPlatform = sdk
        isInitialized = !sdk.isEmpty
        assert(!sdk.isEmpty, "没有指定有效的内购平台")
        
        let iap = IAPManager.shared
        iap.eventsPlatforms = platforms
        iap.lastActiveState = lastSubscribeState
        
        param(&iap.iapSDKParams)
        
        assert(iap.iapSDKParams.iapPlacements.count > 0, "iapPlacements为空")
        assert(iap.iapSDKParams.iapPublicKey.count > 0, "apiPublicKey没有配置")
        assert(iap.iapSDKParams.iapIdentify.count > 0, "Entitlement或者Access level没有配置")
        iap.purchaseWrapper.iapInitialize(configParams: iap.iapSDKParams) { err in
            completion?(err)
            iap.prepareCache()
        }
    }

}
//MARK: - 购买模块 public
extension IAPManager {
    /// 执行购买
    /// - Parameters:
    ///   - designId: paywall的设计id发事件使用
    ///   - paywallSource: paywall弹出节点
    ///   - paywallType: paywall类型
    ///   - productID: 购买所需Product ID
    ///   - buyHandle: 点击paywall进行购买操作的callback
    public func purchase(designId: String,
                         paywallSource: PaywallSource,
                         paywallType: PaywallType,
                         productID: String,
                         buyHandle: IAPPurchaseBlock? = nil) {
        guard Self.isInitialized else {
            let result = IAPInternalError(.configurationError).result
            buyHandle?(result)
            return
        }

        self.sendPaywallTrigerEvent(designId: designId,
                                    productIDs: [productID],
                                    paywallSource: paywallSource,
                                    paywallType: paywallType,
                                    eventsType: .purchase_continued)
        self.purchase(productID: productID) { [weak self] result in
            buyHandle?(result)

            if result.isActive {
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

    /// 执行购买
    /// - Parameters:
    ///   - designId: paywall的设计id发事件使用
    ///   - paywallSource: paywall弹出节点
    ///   - paywallType: paywall类型
    ///   - product: 购买所需product
    ///   - buyHandle: 点击paywall进行购买操作的callback
    public func purchase(designId: String,
                         paywallSource: PaywallSource,
                         paywallType: PaywallType,
                         product: IAPProduct,
                         buyHandle: IAPPurchaseBlock? = nil) {
        guard Self.isInitialized else {
            let result = IAPInternalError(.configurationError).result
            buyHandle?(result)
            return
        }

        let productID = product.productId

        self.sendPaywallTrigerEvent(designId: designId,
                                    productIDs: [productID],
                                    paywallSource: paywallSource,
                                    paywallType: paywallType,
                                    eventsType: .purchase_continued)

        purchaseWrapper.purchase(product: product) { [weak self] result in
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
    /// - Parameter handle: 点击恢复购买操作的callback
    public func restore(handle: ((_ result: IAPPurchaseResult) -> ())?) {
        guard Self.isInitialized else {
            let result = IAPInternalError(.configurationError).result
            handle?(result)
            return
        }
        
        purchaseWrapper.restore { [weak self] result in
            handle?(result)

            guard let self = self else { return }
            let sub_id = self.purchaseWrapper.iapSubID ?? ""
            if let error = result.error {
                var params = [FIREvents.IAPManager_Custom.Parameter : Any]()
                params[.subID] = sub_id
                params[.device] = self.getDevice()
                params[.space] = self.getSpace()
                params[.isSubscribe] = self.lastActiveState
                params[.error] = error.localizedDescription
                params[.code] = error.code
                FIREvents.sendCustomEvents(event: .restoreReceiptKVO, param: params)
            }
        }
    }
    
    public func getOfferingOrPaywall(placementID: String, completion: (( IAPOfferOrPaywall?) -> Void)?) {
        purchaseWrapper.getOfferingOrPaywall(placementID: placementID, completion: completion)
    }
    
    public func login(uid: String, completion: ((Bool) -> Void)?) {
        purchaseWrapper.login(uid: uid, completion: completion)
    }
    
    public func logout(completion: ((Bool) -> Void)?) {
        purchaseWrapper.logout(completion: completion)
    }
    
    public func setAttribution(_ name: IAPAttribution, value: String?) {
        purchaseWrapper.setAttribution(name, value: value)
    }
    
    public func updateProfile(_ name: IAPProfileCategory, value: String?) {
        purchaseWrapper.updateProfile(name, value: value)
    }
    
    /// 以前订阅级别是通过``IAPConfiguration.iapIdentify``传入的，
    /// ``var isActive: Bool { get }`` 方法只会返回传入的``iapIdentify``是否订阅。
    /// 订阅级别在RC上被叫做Entitlement，在Adapty上被叫做Access level
    /// Debug环境下与``isActive``一样，使用``debugCloseIap``标记激活，
    /// 但是标记是全局的，不能针对某一个订阅级别
    /// - Parameter accessLevel: 订阅级别
    /// - Returns: 是否激活
    public func isActive(for accessLevel: String) -> Bool {
        #if DEBUG
            return debugCloseIap ? true : purchaseWrapper.isActive(for: accessLevel)
        #else
            purchaseWrapper.isActive(for: accessLevel)
        #endif
    }
    
    /// 获取对应的product是否还有优惠资格
    public func checkEligibility(
        for product: IAPProduct,
        completion: ((Bool) -> Void)?
    ) {
        purchaseWrapper.checkEligibility(
            for: product,
            completion: completion
        )
    }
}

extension IAPManager {
    
    private func prepareCache() {
        let m = NetworkDetection.shared
        guard m.hasNetwork else {
            hasReloaded = m.add { [weak self] hasNetwork in
                if hasNetwork {
                    self?.reload()
                }
            }
            return
        }
        cacheAllPaywallAndProducts()
    }
    
    private func cacheAllPaywallAndProducts() {
        let placements = iapSDKParams.iapPlacements
        Task { @MainActor in
            var offerDict = [String: IAPOfferOrPaywall]()
            var productsDict = [String: [IAPProduct]]()
            for place in placements {
                guard let offer = await self.getOfferingOrPaywall(placementID: place) else {
                    continue
                }
                offerDict[place] = offer
                let arr = await offer.getProductList()
                productsDict[place] = arr
            }
            self.offerMap = offerDict
            self.productsMap = productsDict
        }
    }
    private func reload() {
        guard let l = hasReloaded else { return }
        cacheAllPaywallAndProducts()
        
        NetworkDetection.shared.remove(listener: l)
        hasReloaded = nil
    }
}

extension IAPManager: SubscriptionViewEventsProtocol {
    
    /// 根据 product id 购买
    /// - Parameters:
    ///   - productID: 外部传入的 产品ID
    ///   - buyHandle: 购买结果回调
    fileprivate func purchase(productID: String, buyHandle: IAPPurchaseBlock?) {
        
        if let product = productsMap.values.flatMap({$0}).first(where: {$0.productId == productID}) {
            purchaseWrapper.purchase(product: product, buyHandle: buyHandle)
            return
        }
        
        let placements = iapSDKParams.iapPlacements

        Task {
            var product: IAPProduct?
            for place in placements {
                guard let paywall = await self.getOfferingOrPaywall(placementID: place)  else {
                    continue
                }
                let products = await paywall.getProductList()
                if let p = products.first(where: { $0.productId ==  productID}) {
                    product = p
                    break
                }
            }
            if let p = product {
                purchaseWrapper.purchase(product: p, buyHandle: buyHandle)
            } else {
                DispatchQueue.main.async {
                    let result = IAPInternalError(.productNotAvailable).result
                    buyHandle?(result)
                }
            }
        }
    }
    
    
    /// 获取指定 placement的 offer或者paywall
    /// - Parameter placementID: 指定的placement
    /// - Returns: [offer/paywall]
    public func getOfferingOrPaywall(placementID: String) async -> IAPOfferOrPaywall? {
        return await withCheckedContinuation { continuation in
            self.getOfferingOrPaywall(placementID: placementID) { result in
                continuation.resume(returning: result)
            }
        }
    }
    
    ///购买指定产品id的异步方法
    public func purchase(
        designId: String,
        paywallSource: PaywallSource,
        paywallType: PaywallType,
        productID: String
    ) async -> IAPPurchaseResult {
        return await withCheckedContinuation { continuation in
            self.purchase(designId: designId, paywallSource: paywallSource, paywallType: paywallType, productID: productID) { result in
                continuation.resume(returning: result)
            }
        }
    }
    
    ///购买指定产品的异步方法
    public func purchase(
        designId: String,
        paywallSource: PaywallSource,
        paywallType: PaywallType,
        product: IAPProduct
    ) async -> IAPPurchaseResult {
        return await withCheckedContinuation { continuation in
            self.purchase(designId: designId, paywallSource: paywallSource, paywallType: paywallType, product: product) { result in
                continuation.resume(returning: result)
            }
        }
    }
    
    ///恢复购买的异步方法
    public func restore() async -> IAPPurchaseResult {
        return await withCheckedContinuation { continuation in
            self.restore { result in
                continuation.resume(returning: result)
            }
        }
    }
    /// 获取指定placement配置的产品列表
    /// - Parameter placementID: 指定的placement
    /// - Returns: 产品列表
    public func getProducts(placementID: String) -> [IAPProduct] {
        return productsMap[placementID] ?? []
    }
    
    /// 获取指定productID的商品
    /// - Parameter productID: 指定的商品ID
    /// - Returns: 商品
    public func getProduct(productID: String) -> IAPProduct? {
        return productsMap.values.flatMap{$0}.first { $0.productId == productID }
    }
    
    public func setAttribution(customAttribution value: String?, key: String) {
        purchaseWrapper.setAttribution(.custom(key: key), value: value)
    }
    
    public func updateProfile(customProperty value: String?, key: String) {
        purchaseWrapper.updateProfile(.custom(key: key), value: value)
    }
}

//MARK: - 弃用的方法
public extension IAPManager {
    
    @available(*, deprecated, message: "使用getOfferingOrPaywall(),然后使用paywall.getProductList()")
    func getPaywallProducts(placementId: String) async -> [IAPProduct] {
        guard let paywall = await getOfferingOrPaywall(placementID: placementId) else {
            return []
        }
        return await paywall.getProductList()
    }
    
    @available(*, deprecated, message: "使用getOfferingOrPaywall(),然后使用paywall.paywallDesigns")
    func getPaywallDesigns(placementId: String) async -> [PaywallDesigns]? {
        guard let paywall = await getOfferingOrPaywall(placementID: placementId) else {
            return nil
        }
        return paywall.paywallDesigns
    }
    
    @available(*, deprecated, message: "使用getOfferingOrPaywall(),然后使用paywall.logShow()方法")
    func logShow(placementId: String) async {
        guard let paywall = await getOfferingOrPaywall(placementID: placementId) else {
            return
        }
        paywall.logShow()
    }
}
