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

public final class IAPManager: NSObject, SubscriptionCommonProtocol, SubscriptionViewEventsProtocol {

    public typealias RCPurchaseResult = RC.PurchaseResult

    //开发时是否直接设置为会员，默认非会员
    public var debugCloseIap = false

    //不管是否已经订阅，是否每次调用接口都尝试弹出paywall，默认已订阅就不再弹出
    public var forcePopUp = false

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
    
    /// IAPManager SDK 初始化配置参数
    private var iapSDKParams: any IAPConfigInit = IAPManagerConfig()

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

    /// events paywallSource 参数缓存
    private var paywallSource: PaywallSource?
    /// events paywallType 参数
    private var paywallType: PaywallType?
    /// events userProperty 参数缓存
    private var userProperty: [String: Any] = [:]

    /// 老版本用户第一次配置revenue cat瞬间的订阅状态
    private var lastActiveState = false

    ///发送的事件平台
    private(set) var eventsPlatforms: Set<Platform> = []
    
    private lazy var purchaseWrapper = purchaseSDK.shared
    
    private var purchaseSDK: IAPManagerInterface.Type {
        return RCManager.self
    }
    
    public override init() {
        super.init()

        let T = purchaseWrapper.iapNotificationType
        NotificationCenter.add(observer: self, selector: #selector(TrialStarted), noti: T.trialStarted)
        NotificationCenter.add(observer: self, selector: #selector(sendSubscriptionRenewedEvent), noti: T.subscriptionRenewed)
        NotificationCenter.add(observer: self, selector: #selector(sendSubscriptionConvertedEvent), noti: T.subscriptionConverted)
    
    }

    /// 优先级最高的基础配置，初始化时必须优先调用
    /// - Parameters:
    ///   - block: 各自的配置信息，必须实现
    ///   - completion: 配置时可能出现的RevenueCat出错信息
    public func config(
        platforms: Set<Platform> = [.firebase],
        block: (
            (_ iapConfig: inout IAPConfigInit) -> Void
        ),
        completion: ((PublicError?) -> Void)? = nil,
        lastSubscribeState: Bool = false
    ) {
        eventsPlatforms = platforms
        
        block(&iapSDKParams)
        
        SuperPaywall.configAPI(
            key: iapSDKParams.iapPaywallPublicKey,
            dataCollectionEnabled: iapSDKParams.iapPaywallDataCollectionEnable,
            language: iapSDKParams.iapPaywallLocaleIdentifier
        )

        RCManager.shared.buildConfig { acInfo in
            acInfo.publicKey = iapSDKParams.iapPublicKey
            acInfo.identify = iapSDKParams.iapIdentify
            acInfo.stripe_identify = iapSDKParams.iapWebIdentify
            acInfo.userID = iapSDKParams.iapUserID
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
    public func popUpRegular(
        viewController: UIViewController,
        triger: String,
        paywallSource: PaywallSource,
        paywallType: PaywallType,
        adaptedJSString: String? = nil,
        userProperty: [String: Any] = [:],
        errorHandle: @escaping ((_ err: Error?) -> Void),
        customHandle: ((_ eventsName: String?) -> Void)? = nil,
        buyHandle: ((_ result: RCPurchaseResult) -> ())? = nil,
        restoreHandle: ((_ result: RCPurchaseResult) -> ())? = nil,
        showHandle: ((_ paywall: SuperPaywall.Interface.PaywallModel?) -> Void)? = nil,
        dismissHandle: ((String?)->())? = nil
    ) {

        self.errorHandle = errorHandle
        self.customHandle = customHandle

        setUpPaywall(viewController: viewController,
                     triger: triger,
                     paywallSource: paywallSource,
                     paywallType: paywallType,
                     userProperty: userProperty,
                     adaptedJSString: adaptedJSString)?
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
                             dismissHandle: ((String?)->())? = nil) {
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
            
            let m_source = self.paywallSource
            let m_type = self.paywallType
            
            self.sendPaywallTrigerEvent(
                designId: SuperPaywall.currentPaywallName ?? "",
                productIDs: [buyProduct.productIdentifier],
                paywallSource: m_source,
                paywallType: m_type,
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
                        paywallSource: m_source,
                        paywallType: m_type,
                        eventsType: .purchase_completed
                    )
                    if let info = self.trialInfo {
                        self.sendTrialStartedEvent(info, designId: superWallName, paywallSource: m_source, paywallType: m_type)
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
        } show: { paywall in
            self.sendPaywallTrigerEvent(
                designId: paywall.name,
                productIDs: paywall.products,
                paywallSource: self.paywallSource,
                paywallType: self.paywallType,
                eventsType: .paywall_viewed
            )
        } hide: { paywall, force in
            if force {
                self.sendPaywallTrigerEvent(
                    designId: paywall.name,
                    productIDs: paywall.products,
                    paywallSource: self.paywallSource,
                    paywallType: self.paywallType,
                    eventsType: .paywall_closed
                )
            }
        }
    }

    /// 追踪Superwall的事件
    /// - Parameter eventsHandler: 事件处理回调（事件名字， 事件参数）
    public func trackSuperwallEvents(eventsHandler: ((_ name: String, _ param: [String: Any]) -> Void)?) {
        SuperPaywall.trackEvents(handler: eventsHandler)
    }
    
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
                             paywallType: PaywallType,
                             userProperty: [String: Any],
                             adaptedJSString: String?) -> Self? {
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
        if let js = adaptedJSString {
            superWall?.add(jsVarContent: js)
        }
        self.paywallSource = paywallSource
        self.paywallType = paywallType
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
            if let bgColor = self?.iapSDKParams.iapPaywallBGColor {
                cfg.bgColor = bgColor 
            }

            if let loadingColor = self?.iapSDKParams.iapPaywallLoadingColor {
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
                    paywallType: self.paywallType,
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
                                                                    paywallType: self.paywallType,
                                                                    eventsType: .purchase_completed)
                                        if let info = self.trialInfo {
                                            self.sendTrialStartedEvent(info, designId: superWall.name, paywallSource: self.paywallSource, paywallType: self.paywallType)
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
                                            paywallType: self.paywallType,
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
    public func dismiss(dismissHandle: ((String?)->())? = nil) -> Self? {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.hide{ [weak self] paywall, force in
            guard let self = self else { return }

            if let superWall = paywall, force {
                self.sendPaywallTrigerEvent(designId: superWall.name,
                                       productIDs: superWall.products,
                                       paywallSource: self.paywallSource,
                                            paywallType: self.paywallType,
                                       eventsType: .paywall_closed)
            }

            dismissHandle?(paywall?.nextTrigger)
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
            
            DispatchQueue.main.async {
                self.errorHandle?(nil)
            }
            return false
        }

        if checkSuperWall {
            guard superWall != nil else {
                
                DispatchQueue.main.async {
                    self.errorHandle?(nil)
                }

                return false
            }
        }

        return true
    }
    
    public func preLoadAllPaywall() {
        guard hasReloadSuperwall == false else { return }
        Superwall.shared.preloadAllPaywalls()
        hasReloadSuperwall = true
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
                         buyHandle: ((_ result: RCPurchaseResult) -> ())? = nil) {
        guard Purchases.isConfigured else {
            let result = RCPurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 23) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
            buyHandle?(result)
            return
        }

        self.sendPaywallTrigerEvent(designId: designId,
                                    productIDs: [productID],
                                    paywallSource: paywallSource,
                                    paywallType: paywallType,
                                    eventsType: .purchase_continued)
        
        RCManager.shared.purchases(productID: productID) { [weak self] result in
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
    
    /// 获取指定offer的产品列表
    ///   - offeringID: 外界传递的offeringID
    ///   - completion: 获取的Products callback
    public func getProducts(offeringID: String) -> [Package] {
        return RCManager.shared.getPackges(offerID: offeringID)
    }
    
    /// 获取指定placement的产品列表
    ///   - placementID: 外界传递的placementID
    public func getProducts(placementID: String) -> [Package] {
        return RCManager.shared.getPackges(forPlacement: placementID)
    }
    
    /// 获取产品信息
    /// - Parameter productID: 外界传递的offeringID
    /// - Returns: 获取的Product
    public func getProduct(productID: String) -> Package? {
        return nil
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

///公开接口
extension IAPManager {
    public var notificationType: any IAPNotification.Type {
        return purchaseWrapper.iapNotificationType
    }
}
