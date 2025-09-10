//
//  SuperWall.swift
//  SuperWall
//
//  Created by chaichai on 2022/12/2.
//

import Foundation
import SuperwallKit
import StoreKit

public extension String {
    static let swPreloadTrigger = "IAPSuperPaywallPreloadTriggers"
}

public final class SuperPaywall {
    private static var prelpadTriggers: Set<String>?
    internal static func clearPrelpadTriggers() {
        if prelpadTriggers == nil {
            return
        }
        Superwall.shared.preloadAllPaywalls()
        prelpadTriggers = nil
    }
    /// 初始化SuperWall
    /// - Parameters:
    ///   - key: server API Key
    ///   - dataCollectionEnabled: 是否开启数据事件收集，开发阶段传入false,上线传入true
    ///   - language: 语言环境，默认nil，使用系统语言
    ///   - autoDismiss: 是否启用Superwall的自动消失
    ///   - autoLoading: 是否启用Superwall在购买的时候自动展示加载动画
    public static func configAPI(
        key: String,
        dataCollectionEnabled: Bool,
        language: String? = nil,
        autoDismiss: Bool = false,
        autoLoading: Bool = false,
        property: [String: Any]? = nil
    ) {
        let opt = SuperwallOptions()
        opt.logging.level = .none
        opt.isExternalDataCollectionEnabled = dataCollectionEnabled
        opt.paywalls.automaticallyDismiss = autoDismiss
        opt.paywalls.transactionBackgroundView = autoDismiss ? .spinner : .none
        
        var editProperty = property
        let cachedTriggers: [String]
        if let arr = editProperty?.removeValue(forKey: .swPreloadTrigger) as? [String] {
            cachedTriggers = arr
        } else {
            cachedTriggers = []
        }
        if cachedTriggers.count > 0 {
            opt.paywalls.shouldPreload = false
            prelpadTriggers = Set(cachedTriggers)
        } else {
            opt.paywalls.shouldPreload = true
        }
        
        if let lan = language {
            opt.localeIdentifier = lan
        }
        Delegate.shared.autoDismiss = autoDismiss
        Superwall.configure(
            apiKey: key,
            purchaseController: Delegate.shared,
            options: opt,
            completion: nil
        )
        Superwall.shared.setUserAttributes(editProperty ?? [:])
        Superwall.shared.delegate = Delegate.shared
        if cachedTriggers.count > 0 {
            Superwall.shared.preloadPaywalls(
                forEvents: Set(cachedTriggers)
            )
        }
    }
    
    
    /// 追踪SuperWall的事件
    /// - Parameters:
    ///   - name: 事件名字
    ///   - param: 事件参数
    public static func trackEvents(handler: ((_ name: String, _ param: [String: Any]) -> Void)?) {
        Delegate.shared.eventsTracker = handler
    }
    
    /// 是否能够触发Paywall
    /// - Parameter ignore: 忽略缓存
    /// - Returns: true if paywall is loaded, otherwise is false
    public static func canTrigger(ignore: Bool = false) -> Bool {
        if ignore {
            return true
        }
        guard Delegate.shared.isReady else {
            return false
        }
        return true
    }
    
    /// 触发Paywall
    /// - Parameters:
    ///   - name: 触发Paywall的活动开关
    ///   - source: paywall来源
    ///   - rooter: 基于那个ViewController展示
    ///   - userProperty: 用户属性
    ///   - force: 强制弹出，忽略没有缓存完成出现加载白屏的问题
    /// - Returns: 链式接口
    public static func triger(_ name: String, source: String,in rooter: UIViewController? = nil, userProperty: [String: Any]? = nil, force: Bool = false) -> Interface {
        if let dict = userProperty {
            Superwall.shared.setUserAttributes(dict)
        }
        return triger(name: name, param: ["paywall_source": source], in: rooter, force: force)
    }
    
    /// 触发Paywall
    /// - Parameters:
    ///   - name: 触发Paywall的活动开关
    ///   - param: 事件参数
    ///   - rooter: 基于那个ViewController
    ///   - userProperty: 用户属性
    ///   - force: 强制弹出，忽略没有缓存完成出现加载白屏的问题
    /// - Returns: 链式接口
    public static func triger(_ name: String, params: [String: Any],in rooter: UIViewController? = nil, userProperty: [String: Any]? = nil, force: Bool = false) -> Interface {
        if let dict = userProperty {
            Superwall.shared.setUserAttributes(dict)
        }
        return triger(name: name, param: params, in: rooter, force: force)
    }
    
    /// 更新用户属性
    public static func setUserAttributes(_ attributes: [String: Any?]) {
        Superwall.shared.setUserAttributes(attributes)
    }
    
    /// 触发Paywall
    /// - Parameters:
    ///   - name: 触发Paywall的活动开关
    ///   - param: 事件参数
    ///   - rooter: 基于那个ViewController展示
    ///   - force: 强制弹出，忽略没有缓存完成出现加载白屏的问题
    /// - Returns: 链式接口
    fileprivate static func triger(name: String, param: [String: Any]? ,in rooter: UIViewController? = nil, force: Bool = false) -> Interface {
        
        guard canTrigger(ignore: force) else {
            return Interface()
        }
        
        guard Superwall.shared.presentedViewController == nil else {
            return Interface()
        }
        
        guard let res = Delegate.shared.createInterface() else {
            return Interface()
        }
        res.event = name
        res.param = param
        
        let handler = PaywallPresentationHandler()
        handler.onError { error in
            let er = error as NSError
            if er.domain == "SWKPresentationError",
               er.code == 102 {
                return
            }
            DispatchQueue.main.async {
                let interface = Delegate.shared.curInterface
                interface?.paywallError?(error)
            }
        }
        handler.onSkip { reason in
            DispatchQueue.main.async {
                let interface = Delegate.shared.curInterface
                switch reason {
                    case .noRuleMatch, .eventNotFound, .holdout:
                        interface?.paywallError?(reason)
                    case .userIsSubscribed:
                        interface?.paywallSkip?(reason.description)
                }
            }
        }
        
        DispatchQueue.main.async {
            if let b = res.isSubscribed?() {
                Superwall.shared.subscriptionStatus = b ? .active : .inactive
            }
            Superwall.shared.register(event: name, params: param, handler: handler)
        }
        return res
    }
    
    ///当前展示的paywall名字
    public static var currentPaywallName: String? {
        return Superwall.shared.latestPaywallInfo?.name
    }
    
}

//MARK: - 非主动触发的paywall事件
extension SuperPaywall {
    
    internal struct PassiveInterface {
        var paywallBuy: (_ product: SKProduct?, _ cbk: ((Interface.PurchaseResult) -> Void)?) -> Void
        var paywallRestored: (_ cbk: ((Error?) -> Void)?) -> Void
        var paywallIsSubscribed: (() -> Bool)?
        var paywallOpenLink: ((_ url: URL) -> Void)?
        var paywallOpenScheme: ((_ url: URL) -> Void)?
        var paywallCustomAction: ((_ name: String) -> Void)?
        
        var paywallShow: ((_ paywall: Interface.PaywallModel) -> Void)?
        var paywallHide: ((_ paywall: Interface.PaywallModel, _ force: Bool) -> Void)?
    }
    
    
    /// 配置非主动触发的Paywall
    /// - Parameters:
    ///   - buy: 购买
    ///   - restore: 恢复
    ///   - openLink: 打开URL
    ///   - openScheme: 打开深链接
    ///   - customAction: 自定义事件
    public static func configPassivePaywall(
        buy: @escaping (_ product: SKProduct?, _ complete: ((Interface.PurchaseResult) -> Void)?) -> Void,
        restore: @escaping ((_ complete: ((Error?) -> Void)?) -> Void),
        isSubscribed: (() -> Bool)?,
        show:((_ paywall: Interface.PaywallModel) -> Void)? = nil,
        hide:((_ paywall: Interface.PaywallModel, _ force: Bool) -> Void)? = nil,
        openLink: ((_ url: URL) -> Void)? = nil,
        openScheme: ((_ url: URL) -> Void)? = nil,
        customAction: ((_ name: String) -> Void)? = nil
    ) {
        
        let item = PassiveInterface(
            paywallBuy: buy,
            paywallRestored: restore,
            paywallIsSubscribed: isSubscribed,
            paywallOpenLink: openLink,
            paywallOpenScheme: openScheme,
            paywallCustomAction: customAction,
            paywallShow: show,
            paywallHide: hide
        )
        Delegate.shared.configPassiveInterface(item)
        
        let b = isSubscribed?() ?? false
        Superwall.shared.subscriptionStatus = b ? .active : .inactive
    }
}

//MARK: - 可选的需要实现的接口
extension SuperPaywall.Interface {
    
    ///购买的结果
    public enum PurchaseResult {
        /// With RevenueCat, this is when the `userCancelled` boolean returns `true` from the purchase
        case cancelled
        /// With RevenueCat, this is when the `isActive` boolean returns `true` from the purchase
        case succeed
        ///The purchase failed for a reason other than the user cancelling
        case failed(Error)
    }
    
    public struct PaywallModel {
        public var name: String
        public var products: [String]
        public var nextTrigger: String?
    }
    
    public struct PaywallLockConfig {
        public var bgColor: UIColor = UIColor(white: 0, alpha: 0.6)
        public var loadingColor: UIColor = .white
    }
    
    ///需要向Web端注入的变量内容
    @discardableResult
    public func add(jsVarContent adapter: String) -> Self {
        self.jsObjectAdapter = adapter
        return self
    }
    
    ///是否已经是订阅状态，如果是订阅状态就返回true
    @discardableResult
    public func isSubscription(_ block: (() -> Bool)?) -> Self {
        self.isSubscribed = block
        return self
    }

    @discardableResult
    public func buyProduct(_ block: ((_ paywall: PaywallModel?, _ product: SKProduct?,_ complete: ((PurchaseResult) -> Void)?) -> Void)?) -> Self {
        self.paywallBuy = block
        return self
    }
    
    @discardableResult
    public func loadingConfig(_ block: ((_ cfg: inout PaywallLockConfig) -> Void)?) -> Self {
        self.loadingStyle = block
        return self
    }
    
    ///发生错误的处理
    @discardableResult
    public func error(_ block: ((_ err: Error?) -> Void)?) -> Self {
        self.paywallError = block
        return self
    }
    
    public func skip(_ block:((_ reason: String) -> Void)?) -> Self {
        self.paywallSkip = block
        return self
    }
    
    //Paywall展示时候的回调
    @discardableResult
    public func show(_ block: ((_ paywall: PaywallModel?) -> Void)?) -> Self {
        self.paywallShow = block
        return self
    }
    
    ///Paywall关闭的回调 force: (true: 手动点击关闭按钮，false: 购买成功或者离开App打开链接等等其他情况的关闭)
    @discardableResult
    public func hide(_ block: ((_ paywall: PaywallModel?, _ force: Bool) -> Void)?) -> Self {
        self.paywallHide = block
        return self
    }
    
    ///Paywall关闭的回调 force: (true: 手动点击关闭按钮，false: 购买成功或者离开App打开链接等等其他情况的关闭)
    @discardableResult
    public func didHide(_ block: ((_ paywall: PaywallModel?, _ force: Bool) -> Void)?) -> Self {
        self.paywallDidHide = block
        return self
    }
    
    ///点击恢复 成功以后务必调用complete()
    @discardableResult
    public func restored(_ block: ((_ paywall: PaywallModel?, _ complete: ((Error?) -> Void)?) -> Void)?) -> Self {
        self.paywallRestored = block
        return self
    }
    
    ///打开URL链接 url: 网页链接
    @discardableResult
    public func openLink(_ block: ((_ url: URL) -> Void)?) -> Self {
        self.paywallOpenLink = block
        return self
    }
    
    /// 打开深链接 url: 深链接地址
    @discardableResult
    public func openScheme(_ block: ((_ url: URL) -> Void)?) -> Self {
        self.paywallOpenScheme = block
        return self
    }
    
    /// 自定义的动作处理
    @discardableResult
    public func handleCustom(_ block: ((_ name: String) -> Void)?) -> Self {
        self.paywallCustomAction = block
        return self
    }
    
    public func dispose() { }
}
