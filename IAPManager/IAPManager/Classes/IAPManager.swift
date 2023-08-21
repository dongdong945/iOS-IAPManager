//
//  IAPManager.swift
//  OOG104
//
//  Created by maning on 2023/1/5.
//  Copyright © 2023 maning. All rights reserved.
//

import Foundation
import StoreKit
import SuperPaywall
import FIREvents
import RC
import RevenueCat
import AppTrackingTransparency
import AdSupport
import SuperwallKit
public final class IAPManager: NSObject, SubscriptionViewEventsProtocol {
    
    public typealias RCPurchaseResult = RC.PurchaseResult

    //开发时是否直接设置为会员，默认非会员
    public var debugCloseIap = false

    //开发时是否关闭断言， 默认不关闭
    public var debugCloseAssert = false

    //不管是否已经订阅，是否每次调用接口都尝试弹出paywall，默认已订阅就不再弹出
    public var forcePopUp = false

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
        /// superwall控制台配置的key
        case superWallkey
        /// superwall数据收集是否开启，开发测试环境最好禁用
        case superWallDataCollectionEnable
        ///RevenueCat控制台配置的identify
        case revenueCatIdentify
        /// RevenueCat控制台配置的publicKey
        case revenueCatPublicKey
    }

    /// 初始化需要的UI配置
    public enum UIConfigKeys: String {
        /// superwall背景颜色的key
        case superWallBgColorKey
        ///RevenueCat加载蒙层颜色的key
        case superWallLodingColorKey
    }

    /// 是否已经初始化配置
    private var isInitialized = false

    /// 外部传入的接口，当无法弹出superwall时的预置处理（比如各项目弹出内置paywall单独使用RevenueCat接口完成支付）
    private var errorHandle: ((_ err: Error?) -> Void)?
    
    /// 外部传入的接口，当与弹出的superwall交互时的自定义事件处理
    private var customHandle: ((_ eventsName: String?) -> Void)?

    /// 初始化的superwall临时缓存
    private var superWall: SuperPaywall.Interface?

    /// 监听网络状态变化后再次缓存superwall
    private var hasReloadSuperwall: Bool = false
    
    /// 初始化的superwall UI配置
    private var uiConfig: [UIConfigKeys: Any] = [:]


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
    public func config(block: ((_ accessConfigDict: inout [AccessKeys: String],
                                _ uiConfigDict: inout [UIConfigKeys: Any]) -> Set<Platform>),
                       completion: ((PublicError?) -> Void)? = nil,
                       isSandboxEnv: Bool = false,
                       _ lastSubscribeState: Bool = false) {
        var accessConfig = [AccessKeys: String]()
        var uiConfig = [UIConfigKeys: Any]()

        eventsPlatforms = block(&accessConfig, &uiConfig)

        if debugCloseAssert == false {
            assert(accessConfig.keys.count > 0, "IAPManager not config.")
            accessConfig.keys.forEach { key in
                assert(accessConfig[key]?.isEmpty == false, "\(key.rawValue) not config.")
            }
        }

        let collectionEnable: Bool
        if let b = accessConfig[.superWallDataCollectionEnable], b == "false" {
            collectionEnable = false
        } else {
            collectionEnable = true
        }
        SuperPaywall.configAPI(
            key: accessConfig[.superWallkey] ?? "",
            dataCollectionEnabled: collectionEnable
        )

        RCManager.shared.isSandbox = isSandboxEnv
        RCManager.shared.buildConfig { acInfo in
            acInfo.identify = accessConfig[.revenueCatIdentify] ?? ""
            acInfo.publicKey = accessConfig[.revenueCatPublicKey] ?? ""
        } completion: { error in
            completion?(error)
        }

        uiConfig.forEach { dict in
            self.uiConfig[dict.key] = dict.value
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

    ///  常规方式触发弹出SuperWall
    /// - Parameters:
    ///   - viewController: 弹出Superwall的viewController
    ///   - triger: 触发弹出的条件，通常在superwall控制台配置
    ///   - paywallSource: 触发弹出的页面类型
    ///   - userProperty: 用户自定义收集传递的参数字典
    ///   - buyHandle: 点击SuperWall进行购买操作的callback
    ///   - restoreHandle: 点击SuperWall进行恢复购买操作的callback
    ///   - showHandle: 弹出Superwall后的callback，相关参数：paywall: 展示的Superwall页面
    ///   - dismissHandle: Superwall消失后的callback
    ///   - errorHandle: 弹出Superwall过程中出现的错误，相关参数：error: 错误信息
    public func popUpRegular(viewController: UIViewController,
                      triger: String,
                      paywallSource: PaywallSource,
                      userProperty: [String: Any] = [:],
                      errorHandle: @escaping ((_ err: Error?) -> Void),
                      customHandle: ((_ eventsName: String?) -> Void)? = nil,
                      buyHandle: ((_ result: RCPurchaseResult) -> ())? = nil,
                      restoreHandle: ((_ result: RCPurchaseResult) -> ())? = nil,
                      showHandle: ((_ paywall: SuperPaywall.Interface.PaywallModel?) -> Void)? = nil,
                      dismissHandle: (()->())? = nil) {

        self.errorHandle = errorHandle
        self.customHandle = customHandle

        setUpPaywall(viewController: viewController,
                    triger: triger,
                    paywallSource: paywallSource,
                    userProperty: userProperty)?
        .configPaywallUI()?
        .checkSubscriptionState()?
        .purchase(buyHandle: buyHandle)?
        .restore(restoreHandle: restoreHandle)?
        .show(showHandle: showHandle)?
        .dismiss(dismissHandle: dismissHandle)?
        .error(errorHandle: errorHandle)?
        .custom()
    }

    ///  通过Events方式触发弹出SuperWall
    /// - Parameters:
    ///   - name: Events名称
    ///   - params: Events参数
    ///   - userProperty: 用户自定义收集传递的参数字典
    ///   - buyHandle: 点击SuperWall进行购买操作的callback
    ///   - restoreHandle: 点击SuperWall进行恢复购买操作的callback
    ///   - showHandle: 弹出Superwall后的callback，相关参数：paywall: 展示的Superwall页面
    ///   - dismissHandle: Superwall消失后的callback
    ///   - errorHandle: 弹出Superwall过程中出现的错误，相关参数：error: 错误信息
    public func popUpByEvent<T: FIREventSendable>(name: T,
                             params: [T.Parameter: Any],
                             userProperty: [String: Any] = [:],
                             errorHandle: @escaping ((_ err: Error?) -> Void),
                             buyHandle: ((_ result: RCPurchaseResult) -> ())? = nil,
                             restoreHandle: ((_ result: RCPurchaseResult) -> ())? = nil,
                             showHandle: ((_ paywall: SuperPaywall.Interface.PaywallModel?) -> Void)? = nil,
                             dismissHandle: (()->())? = nil) {
        self.errorHandle = errorHandle

        setUpEventsPaywall(name: name,
                          params: params,
                          userProperty: userProperty)?
        .configPaywallUI()?
        .checkSubscriptionState()?
        .purchase(buyHandle: buyHandle)?
        .restore(restoreHandle: restoreHandle)?
        .show(showHandle: showHandle)?
        .dismiss(dismissHandle: dismissHandle)?
        .error(errorHandle: errorHandle)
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
//MARK: - 非主动触发的SuperWall处理
extension IAPManager {
    
    /// 非主动触发的SuperWall处理
    /// - Parameters:
    ///   - buyHandler: 购买处理
    ///   - restoreHandler: 恢复处理
    ///   - isSubscribedHandler: 是否订阅（便于后台控制订阅用户不展示paywall）
    public func enablePassivePaywall(
        buyHandler: @escaping (_ result: RCPurchaseResult) -> Void,
        restoreHandler: @escaping (_ result: RCPurchaseResult) -> Void,
        isSubscribedHandler: @escaping () -> Bool
    ) {
        SuperPaywall.configPassivePaywall { product, complete in
            guard let buyProduct = product else {
                let result = RCPurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 5) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
                complete?(.failed(ErrorCode.productNotAvailableForPurchaseError))
                buyHandler(result)
                return
            }
            
            self.sendPaywallTrigerEvent(
                designId: SuperPaywall.currentPaywallName ?? "",
                productIDs: [buyProduct.productIdentifier],
                paywallSource: self.paywallSource,
                eventsType: .purchase_continued
            )
            
            RCManager.shared.purchases(product: buyProduct) { [weak self] result in
                guard let self = self else { return }
                
                DispatchQueue.main.async {
                    if result.userCancel{
                        complete?(.cancelled)
                        buyHandler(result)
                        return
                    }
                    if let resultError = result.error, resultError.localizedDescription.count > 0 {
                        //TODO: - show Network/Result ErrorAlert
                        complete?(.failed(resultError))
                        buyHandler(result)
                        return
                    }
                    guard result.isBuySucess || result.isActive else {
                        complete?(.failed(ErrorCode.productNotAvailableForPurchaseError))
                        buyHandler(result)
                        return
                    }
                    complete?(.succeed)
                    buyHandler(result)
                    guard let productIdsSuffix = buyProduct.productIdentifier.components(separatedBy: ".").last else {
                        return
                    }
                    let superWallName: String =
                    SuperPaywall.currentPaywallName ?? ""
                    self.sendPaywallTrigerEvent(
                        designId: superWallName,
                        productIDs: [buyProduct.productIdentifier],
                        paywallSource: nil,
                        eventsType: .purchase_completed
                    )
                    if self.isTrialStarted {
                        self.sendPaywallTrigerEvent(
                            designId: superWallName,
                            productIDs: [buyProduct.productIdentifier],
                            paywallSource: nil,
                            eventsType: .trial_started
                        )
                    }
                }
            }
        } restore: { complete in
            RCManager.shared.restore { [weak self] result in
                DispatchQueue.main.async {
                    let err: Error?
                    if result.isActive {
                        err = nil
                    } else {
                        if let e = result.error {
                            err = e
                        } else {
                            err = ErrorCode.unknownError
                        }
                    }
                    complete?(err)
                    restoreHandler(result)
                }
                guard let self = self else { return }
                if let error = result.error {
                    var params = [FIREvents.IAPManager_Custom.Parameter : Any]()
                    params[.subID] = Purchases.shared.appUserID.replacingOccurrences(of: "$RCAnonymousID:", with: "")
                    params[.device] = self.getDevice()
                    params[.space] = self.getSpace()
                    params[.isSubscribe] = self.lastActiveState
                    params[.error] = error.localizedDescription
                    params[.code] = error.code
                    FIREvents.sendCustomEvents(event: .restoreReceiptKVO, param: params)
                }
            }
        } isSubscribed: {
            return isSubscribedHandler()
        }
    }
}

//MARK: - SuperWall + RevenueCat
extension IAPManager {

    ///  常规方式触发弹出SuperWall
    /// - Parameters:
    ///   - viewController: 弹出Superwall的viewController
    ///   - triger: 触发弹出的条件，通常在superwall控制台配置
    ///   - paywallSource: 触发弹出的页面类型
    ///   - userProperty: 用户自定义收集传递的参数字典
    @discardableResult
    public func setUpPaywall(viewController: UIViewController,
                             triger: String,
                             paywallSource: PaywallSource,
                             userProperty: [String: Any]) -> Self? {
        guard debugCloseIap == false else { return nil }

        guard checkInitial() else { return nil }

        guard SuperPaywall.canTrigger() else {
            DispatchQueue.main.async {
                self.errorHandle?(nil)
            }
            return nil
        }

        superWall = SuperPaywall.triger(triger,
                                     source: paywallSource.sourceName,
                                     in: viewController,
                                     userProperty: userProperty)
        self.paywallSource = paywallSource
        self.userProperty = userProperty

        return self
    }

    ///  通过Events方式触发弹出SuperWall
    /// - Parameters:
    ///   - name: Events名称
    ///   - params: Events参数
    ///   - userProperty: 用户自定义收集传递的参数字典
    @discardableResult
    public func setUpEventsPaywall<T: FIREventSendable>(name: T,
                                                       params: [T.Parameter: Any],
                                                       userProperty: [String: Any]) -> Self? {
        guard debugCloseIap == false else { return nil }

        guard checkInitial() else { return nil }

        guard SuperPaywall.canTrigger() else {
            DispatchQueue.main.async {
                self.errorHandle?(nil)
            }
            return nil
        }

        guard let vc = IAPManager.topViewController() else { return nil }

        var dict: [String: Any] = [:]
        params.forEach { (k, v) in
            dict[k.rawValue] = v
        }

        superWall = SuperPaywall.triger(
            name.rawValue,
            params: dict,
            in: vc,
            userProperty: userProperty
        )

        self.userProperty = userProperty

        return self
    }

    ///  弹出paywall的背景色设置
    /// - Parameters:
    ///   - bgColor: 弹出paywall的背景色
    ///   - loadingColor: 弹出paywall的loading图层背景色
    /// - Returns: IAPManager实例
    @discardableResult
    public func configPaywallUI() -> Self? {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.loadingConfig{ [weak self] cfg in
            guard let self = self else { return }
            if let bgColor = self.uiConfig[.superWallBgColorKey] as? UIColor {
                cfg.bgColor = bgColor //bgColor: UIColor = UIColor(white: 0, alpha: 0.5)
            }

            if let loadingColor = self.uiConfig[.superWallLodingColorKey] as? UIColor {
                cfg.loadingColor = loadingColor
            }
        }
        return self
    }

    /// 检查当前的订阅状态
    /// - Returns: IAPManager实例
    @discardableResult
    public func checkSubscriptionState() -> Self? {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.isSubscription{ [weak self] in
            guard let self = self, self.forcePopUp else { return false }

            return RCManager.shared.isActive
        }
        return self
    }

    ///  执行购买
    /// - Parameter buyHandle: 点击paywall进行购买操作的callback
    /// - Returns: IAPManager实例
    @discardableResult
    public func purchase(buyHandle: ((_ result: RCPurchaseResult) -> ())? = nil) -> Self? {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.buyProduct({ paywall, product, complete in

            if let buyProduct = product {
                self.sendPaywallTrigerEvent(
                    designId: paywall?.name ?? "",
                    productIDs: [buyProduct.productIdentifier],
                    paywallSource: self.paywallSource,
                    eventsType: .purchase_continued
                )
                
                RCManager.shared.purchases(product: buyProduct) { [weak self] result in
                    guard let self = self else { return }

                    DispatchQueue.main.async {
                        defer {
                            buyHandle?(result)
                        }

                        if result.userCancel{
                            complete?(.cancelled)
                            return
                        }

                        if let resultError = result.error, resultError.localizedDescription.count > 0 {
                            //TODO: - show Network/Result ErrorAlert
                            complete?(.failed(resultError))
                        } else {
                            if result.isBuySucess || result.isActive {

                                if let superWall = paywall {
                                    if let productIdsSuffix = buyProduct.productIdentifier.components(separatedBy: ".").last {
                                        self.sendPaywallTrigerEvent(designId: superWall.name,
                                                                    productIDs: [buyProduct.productIdentifier],
                                                                    paywallSource: self.paywallSource,
                                                                    eventsType: .purchase_completed)
                                        if self.isTrialStarted {
                                            self.sendPaywallTrigerEvent(designId: superWall.name,
                                                                        productIDs: [buyProduct.productIdentifier],
                                                                        paywallSource: self.paywallSource,
                                                                        eventsType: .trial_started)
                                        }
                                    }
                                }

                                complete?(.succeed)
                            } else {
                                complete?(.failed(ErrorCode.unknownError))
                            }
                        }
                    }
                }
            }else {
                let result = RCPurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 5) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
                buyHandle?(result)
                complete?(.failed(ErrorCode.productNotAvailableForPurchaseError))
            }

        })

        return self
    }

    ///  执行恢复购买
    /// - Parameter restoreHandle: 点击paywall进行恢复购买操作的callback
    /// - Returns: IAPManager实例
    @discardableResult
    public func restore(restoreHandle: ((_ result: RCPurchaseResult) -> ())? = nil) -> Self? {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.restored{ [weak self] paywall, complete in
            self?.doRestore(handle: { result in
                let err: Error?
                if result.isActive {
                    err = nil
                } else {
                    if let e = result.error {
                        err = e
                    } else {
                        err = ErrorCode.unknownError
                    }
                }
                complete?(err)
                restoreHandle?(result)
            })
        }
        return self
    }

    ///  弹出paywall后的设置
    /// - Parameter showHandle: 弹出paywall后的callback
    ///  - paywall：当前弹出的paywall
    /// - Returns: IAPManager实例
    @discardableResult
    public func show(showHandle: ((_ paywall: SuperPaywall.Interface.PaywallModel?) -> Void)? = nil) -> Self? {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.show { [weak self] paywall in
            guard let self = self else { return }

            if let superWall = paywall {
                self.sendPaywallTrigerEvent(designId: superWall.name,
                                       productIDs: superWall.products,
                                       paywallSource: self.paywallSource,
                                       eventsType: .paywall_viewed)
            }

            showHandle?(paywall)
        }
        return self
    }

    ///  paywall消失后的设置
    /// - Parameter dismissHandle: paywall消失后的callback
    /// - Returns: IAPManager实例
    @discardableResult
    public func dismiss(dismissHandle: (()->())? = nil) -> Self? {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.hide{ [weak self] paywall, force in
            guard let self = self else { return }

            if let superWall = paywall {
                self.sendPaywallTrigerEvent(designId: superWall.name,
                                       productIDs: superWall.products,
                                       paywallSource: self.paywallSource,
                                       eventsType: .paywall_closed)
            }

            dismissHandle?()
            self.superWall = nil
        }
        return self
    }

    ///  弹出paywall过程中的错误处理
    /// - Parameter errorHandle: 弹出paywall过程中出错的callback
    ///  - err：弹出时的错误信息
    /// - Returns: IAPManager实例
    @discardableResult
    public func error(errorHandle: ((_ err: Error?) -> Void)? = nil) -> Self? {
        guard checkInitial(andSuperWall: true) else { return self }

        if debugCloseAssert == false {
            assert(superWall != nil, "paywall not setUp.")
        }

        superWall?.error { [weak self] err in
            //TODO: - showErrorAlert
            self?.errorHandle?(err)
        }
        return self
    }

    @discardableResult
    public func custom() -> Self? {
        guard checkInitial(andSuperWall: true) else { return self }
        superWall?.handleCustom{ [weak self] name in
            self?.customHandle?(name)
        }
        
        return self
    }
    
    func checkInitial(andSuperWall checkSuperWall: Bool = false) -> Bool {
        guard isInitialized else {
            if debugCloseAssert == false {
                assert(false, "IAPManager not initialized.")
            }

            DispatchQueue.main.async {
                self.errorHandle?(nil)
            }
            return false
        }

        if checkSuperWall {
            guard superWall != nil else {
                if debugCloseAssert == false {
                    assert(false, "paywall not ready.")
                }

                DispatchQueue.main.async {
                    self.errorHandle?(nil)
                }

                return false
            }
        }

        return true
    }
}

//MARK: - Only RevenueCat
extension IAPManager {

    ///  获取产品信息
    /// - Parameters:
    ///   - offeringID: 外界传递的offeringID
    ///   - completion: 获取的Products callback
    public func getProducts(offeringID: String,
                            completion: ((_ products: [RevenueCat.StoreProduct], _ error: PublicError?) -> Void)?) {
        RCManager.shared.getProducts(withOfferingID: offeringID, completion: completion)
    }

    /// 执行购买
    /// - Parameters:
    ///   - productID: 购买所需Product ID
    ///   - buyHandle: 点击paywall进行购买操作的callback
    public func purchase(designId: String,
                         paywallSource: PaywallSource,
                         productID: String,
                         buyHandle: ((_ result: RCPurchaseResult) -> ())? = nil) {
        guard Purchases.isConfigured else {
            let result = RCPurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
            buyHandle?(result)
            return
        }

        self.sendPaywallTrigerEvent(designId: designId,
                                    productIDs: [productID],
                                    paywallSource: paywallSource,
                                    eventsType: .purchase_continued)
        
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
    public func doRestore(handle: ((_ result: RCPurchaseResult) -> ())? = nil) {
        guard Purchases.isConfigured else {
            let result = RCPurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
            handle?(result)
            return
        }

        RCManager.shared.restore { [weak self] result in
            handle?(result)

            guard let self = self else { return }
            if let error = result.error {
                var params = [FIREvents.IAPManager_Custom.Parameter : Any]()
                params[.subID] = Purchases.shared.appUserID.replacingOccurrences(of: "$RCAnonymousID:", with: "")
                params[.device] = self.getDevice()
                params[.space] = self.getSpace()
                params[.isSubscribe] = self.lastActiveState
                params[.error] = error.localizedDescription
                params[.code] = error.code
                FIREvents.sendCustomEvents(event: .restoreReceiptKVO, param: params)
            }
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

extension IAPManager {
    public func preLoadAllPaywall() {
        guard hasReloadSuperwall == false else { return }
        Superwall.shared.preloadAllPaywalls()
        hasReloadSuperwall = true
    }
}
