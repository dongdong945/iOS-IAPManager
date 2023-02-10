//
//  IAPManager.swift
//  OOG104
//
//  Created by maning on 2023/1/5.
//  Copyright © 2023 maning. All rights reserved.
//

import Foundation
import StoreKit
import SuperWall
import FIREvents
import RC
import RevenueCat

public final class IAPManager: NSObject {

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
        return RCManager.shared.isActive
    }

    //是否从试用期转化为正式会员
    public var isTrialConvert: Bool {
        return RCManager.shared.isTrialConvert
    }


    /// 初始化需要的配置
    public enum AccessKeys: String {
        /// superwall控制台配置的key
        case superWallkey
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
    private var defaultHandle: (() -> Void)?

    /// 无法弹出superwall时，是否已经调用过预置处理接口
    private var isHandlePreProcessing = false

    /// 初始化的superwall临时缓存
    private var superWall: SuperWall.Interface?

    /// 初始化的superwall UI配置
    private var uiConfig: [UIConfigKeys: Any] = [:]

    /// 优先级最高的基础配置，初始化时必须优先调用
    /// - Parameters:
    ///   - block: 各自的配置信息，必须实现
    ///   - completion: 配置时可能出现的RevenueCat出错信息
    public func config(block: ((_ accessConfigDict: inout [AccessKeys: String],
                                _ uiConfigDict: inout [UIConfigKeys: Any]) -> Void),
                       completion: ((PublicError?) -> Void)? = nil) {
        var accessConfig = [AccessKeys: String]()
        var uiConfig = [UIConfigKeys: Any]()

        block(&accessConfig, &uiConfig)

        if debugCloseAssert == false {
            assert(accessConfig.keys.count > 0, "IAPManager not config.")
            accessConfig.keys.forEach { key in
                assert(accessConfig[key]?.isEmpty == false, "\(key.rawValue) not config.")
            }
        }

        SuperWall.configAPI(key: accessConfig[.superWallkey] ?? "")

        RCManager.shared.buildConfig { acInfo in
            acInfo.identify = accessConfig[.revenueCatIdentify] ?? ""
            acInfo.publicKey = accessConfig[.revenueCatPublicKey] ?? ""
        } completion: { error in
            completion?(error)
        }

        uiConfig.forEach { dict in
            self.uiConfig[dict.key] = dict.value
        }

        isInitialized = true
    }

    ///  常规方式触发弹出SuperWall
    /// - Parameters:
    ///   - viewController: 弹出Superwall的viewController
    ///   - triger: 触发弹出的条件，通常在superwall控制台配置
    ///   - fromPage: 触发弹出的统计事件名称
    ///   - userProperty: 用户自定义收集传递的参数字典
    ///   - buyHandle: 点击SuperWall进行购买操作的callback
    ///   - restoreHandle: 点击SuperWall进行恢复购买操作的callback
    ///   - showHandle: 弹出Superwall后的callback，相关参数：paywall: 展示的Superwall页面
    ///   - dismissHandle: Superwall消失后的callback
    ///   - errorHandle: 弹出Superwall过程中出现的错误，相关参数：error: 错误信息
    ///   - defaultHandle: 提供给外部的接口，当无法弹出superwall时的自定义处理
    public func popUpRegular(viewController: UIViewController,
                      triger: String,
                      fromPage: String,
                      userProperty: [String: Any] = [:],
                      buyHandle: ((_ result: PurchaseResult) -> ())? = nil,
                      restoreHandle: ((_ result: PurchaseResult) -> ())? = nil,
                      showHandle: ((_ paywall: SuperWall.Interface.PaywallModel?) -> Void)? = nil,
                      dismissHandle: (()->())? = nil,
                      errorHandle: ((_ err: Error?) -> Void)? = nil,
                      defaultHandle: (() -> Void)? = nil) {

        setUpPaywall(viewController: viewController,
                    triger: triger,
                    fromPage: fromPage,
                    userProperty: userProperty)
        .configPaywallUI()
        .checkSubscriptionState()
        .purchase(buyHandle: buyHandle)
        .restore(restoreHandle: restoreHandle)
        .show(showHandle: showHandle)
        .dismiss(dismissHandle: dismissHandle)
        .error(errorHandle: errorHandle)
        .preProcessing(defaultHandle: defaultHandle)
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
    ///   - defaultHandle: 提供给外部的接口，当无法弹出superwall时的自定义处理
    public func popUpByEvent<T: FIREventSendable>(name: T,
                                           params: [T.Parameter: Any],
                                           userProperty: [String: Any] = [:],
                                           buyHandle: ((_ result: PurchaseResult) -> ())? = nil,
                                           restoreHandle: ((_ result: PurchaseResult) -> ())? = nil,
                                           showHandle: ((_ paywall: SuperWall.Interface.PaywallModel?) -> Void)? = nil,
                                           dismissHandle: (()->())? = nil,
                                           errorHandle: ((_ err: Error?) -> Void)? = nil,
                                           defaultHandle: (() -> Void)? = nil) {
        setUpEventsPaywall(name: name,
                          params: params,
                          userProperty: userProperty)
        .configPaywallUI()
        .checkSubscriptionState()
        .purchase(buyHandle: buyHandle)
        .restore(restoreHandle: restoreHandle)
        .show(showHandle: showHandle)
        .dismiss(dismissHandle: dismissHandle)
        .error(errorHandle: errorHandle)
        .preProcessing(defaultHandle: defaultHandle)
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

//MARK: - SuperWall + RevenueCat
extension IAPManager {

    ///  常规方式触发弹出SuperWall
    /// - Parameters:
    ///   - viewController: 弹出Superwall的viewController
    ///   - triger: 触发弹出的条件，通常在superwall控制台配置
    ///   - fromPage: 触发弹出的统计事件名称
    ///   - userProperty: 用户自定义收集传递的参数字典
    @discardableResult
    public func setUpPaywall(viewController: UIViewController,
                             triger: String,
                             fromPage: String,
                             userProperty: [String: Any]) -> Self {
        guard debugCloseIap == false else { return self }

        guard checkInitial() else { return self }

        guard SuperWall.canTrigger() else {
            if isHandlePreProcessing == false {
                defaultHandle?()
                isHandlePreProcessing = true
            }
            return self
        }

        superWall = SuperWall.triger(triger,
                         source: fromPage,
                         in: viewController,
                         userProperty: userProperty)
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
                                                       userProperty: [String: Any]) -> Self {
        guard debugCloseIap == false else { return self }

        guard checkInitial() else { return self }

        guard SuperWall.canTrigger() else {
            if isHandlePreProcessing == false {
                defaultHandle?()
                isHandlePreProcessing = true
            }
            return self
        }

        guard let vc = IAPManager.topViewController() else { return self }

        var dict: [String: Any] = [:]
        params.forEach { (k, v) in
            dict[k.rawValue] = v
        }

        superWall = SuperWall.triger(
            name.rawValue,
            params: dict,
            in: vc,
            userProperty: userProperty
        )

        return self
    }

    ///  弹出paywall的背景色设置
    /// - Parameters:
    ///   - bgColor: 弹出paywall的背景色
    ///   - loadingColor: 弹出paywall的loading图层背景色
    /// - Returns: IAPManager实例
    @discardableResult
    public func configPaywallUI() -> Self {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.loadingConfig{ [weak self] cfg in
            guard let self = self else { return }
            if let bgColor = self.uiConfig[.superWallBgColorKey] as? UIColor {
                cfg.bgColor = bgColor //bgColor: UIColor = UIColor(white: 0, alpha: 0.5)
            }

            if let loadingColor = self.uiConfig[.superWallLodingColorKey] as? UIColor {
                cfg.loadingColor = loadingColor //UIColor(hexStr: "#612C8A", alpha: 1)
            }
        }
        return self
    }

    /// 检查当前的订阅状态
    /// - Returns: IAPManager实例
    @discardableResult
    public func checkSubscriptionState() -> Self {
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
    public func purchase(buyHandle: ((_ result: PurchaseResult) -> ())? = nil) -> Self {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.buyProduct({ paywall, product, complete in

            if let buyProduct = product {
                RCManager.shared.purchases(product: buyProduct) { result in
                    DispatchQueue.main.async {
                        defer {
                            buyHandle?(result)
                        }

                        if result.userCancel{
                            complete?(false)
                            return
                        }

                        if let resultError = result.error, resultError.localizedDescription.count > 0 {
                            //TODO: - show Network/Result ErrorAlert
                            complete?(false)
                        } else {
                            if result.isBuySucess || result.isActive {
                                complete?(true)
                            } else {
                                complete?(false)
                            }
                        }
                    }
                }
            }else {
                let result = PurchaseResult(isBuySucess: false, isActive: false, error: PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 5) as? NSError)?.code ?? 0, userInfo: nil), userCancel: false, firstDate: nil)
                buyHandle?(result)
                complete?(false)
            }

        })

        return self
    }

    ///  执行恢复购买
    /// - Parameter restoreHandle: 点击paywall进行恢复购买操作的callback
    /// - Returns: IAPManager实例
    @discardableResult
    public func restore(restoreHandle: ((_ result: PurchaseResult) -> ())? = nil) -> Self {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.restored{ [weak self] paywall, complete in
            self?.doRestore(handle: { result in
                complete?(result.isActive)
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
    public func show(showHandle: ((_ paywall: SuperWall.Interface.PaywallModel?) -> Void)? = nil) -> Self {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.show { paywall in
            showHandle?(paywall)
        }
        return self
    }

    ///  paywall消失后的设置
    /// - Parameter dismissHandle: paywall消失后的callback
    /// - Returns: IAPManager实例
    @discardableResult
    public func dismiss(dismissHandle: (()->())? = nil) -> Self {
        guard checkInitial(andSuperWall: true) else { return self }

        superWall?.hide{ [weak self] paywall, force in
            dismissHandle?()
            self?.superWall = nil
        }
        return self
    }

    ///  弹出paywall过程中的错误处理
    /// - Parameter errorHandle: 弹出paywall过程中出错的callback
    ///  - err：弹出时的错误信息
    /// - Returns: IAPManager实例
    @discardableResult
    public func error(errorHandle: ((_ err: Error?) -> Void)? = nil) -> Self {
        guard checkInitial(andSuperWall: true) else { return self }

        if debugCloseAssert == false {
            assert(superWall != nil, "paywall not setUp.")
        }

        superWall?.error { err in
            //TODO: - showErrorAlert
            errorHandle?(err)
        }
        return self
    }

    @discardableResult
    public func preProcessing(defaultHandle: (() -> Void)? = nil) -> Self {
        self.defaultHandle = defaultHandle
        return self
    }

    func checkInitial(andSuperWall checkSuperWall: Bool = false) -> Bool {
        guard isInitialized else {
            if debugCloseAssert == false {
                assert(false, "IAPManager not initialized.")
            }

            if isHandlePreProcessing == false {
                defaultHandle?()
                isHandlePreProcessing = true
            }
            return false
        }

        if checkSuperWall {
            guard superWall != nil else {
                if debugCloseAssert == false {
                    assert(false, "paywall not ready.")
                }

                if isHandlePreProcessing == false {
                    defaultHandle?()
                    isHandlePreProcessing = true
                }

                return false
            }
        }

        return true
    }
}

//MARK: - Only RevenueCat
extension IAPManager {
    /// 执行购买
    /// - Parameters:
    ///   - productID: 购买所需Product ID
    ///   - buyHandle: 点击paywall进行购买操作的callback
    public func purchase(productID: String, buyHandle: ((_ result: PurchaseResult) -> ())? = nil) {
        RCManager.shared.purchases(productID: productID, completion: buyHandle)
    }

    ///  执行恢复购买
    /// - Parameter restoreHandle: 点击paywall进行恢复购买操作的callback
    /// - Returns: IAPManager实例
    @discardableResult
    public func doRestore(handle: ((_ result: PurchaseResult) -> ())? = nil) {
        RCManager.shared.restore { result in
            handle?(result)
        }
    }
}

//MARK: - Events 相关
extension IAPManager {

    ///  获取年平均价格
    /// - Parameters:
    ///   - productID: 购买的产品ID
    ///   - per: 1年对应的目标数。目标是周，就是52周； 目标是月，就是12个月
    /// - Returns: 年平均价格字符串
    public func getYearPerPrice(productID: String, per: Float) -> String {
        return RCManager.shared.getYearPerPrice(pruductID: productID, per: per)
    }


    /// 获取订阅价格
    /// - Parameter productID: 购买的产品ID
    /// - Returns: 产品价格信息，类型是Double和String构成的元祖，即既包含价格的纯数字，也包含字符串
    public func getSubscriptionPrice(productID: String) -> (num: Double, str: String) {
        return RCManager.shared.getSubscriptionPrice(productId: productID)
    }
}

public extension UIColor {
    convenience init(hexNum: Int, alpha: Float = 1.0) {
        let hexString = String(format: "%06X", hexNum)
        self.init(hexStr: hexString, alpha: alpha)
    }

    convenience init(hexStr: String, alpha: Float = 1.0) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var mAlpha: CGFloat = CGFloat(alpha)
        var minusLength = 0

        let scanner = Scanner(string: hexStr)

        if hexStr.hasPrefix("#") {
            if #available(iOS 13.0, *) {
                scanner.currentIndex = scanner.string.index(scanner.string.startIndex, offsetBy: "#".count)
            }
            minusLength = 1
        }
        if hexStr.hasPrefix("0x") {
            if #available(iOS 13.0, *) {
                scanner.currentIndex = scanner.string.index(scanner.string.startIndex, offsetBy: "0x".count)
            }
            minusLength = 2
        }
        var hexValue: UInt64 = 0
        scanner.scanHexInt64(&hexValue)
        switch hexStr.count - minusLength {
        case 3:
            red = CGFloat((hexValue & 0xF00) >> 8) / 15.0
            green = CGFloat((hexValue & 0x0F0) >> 4) / 15.0
            blue = CGFloat(hexValue & 0x00F) / 15.0
        case 4:
            red = CGFloat((hexValue & 0xF000) >> 12) / 15.0
            green = CGFloat((hexValue & 0x0F00) >> 8) / 15.0
            blue = CGFloat((hexValue & 0x00F0) >> 4) / 15.0
            mAlpha = CGFloat(hexValue & 0x000F) / 15.0
        case 6:
            red = CGFloat((hexValue & 0xFF0000) >> 16) / 255.0
            green = CGFloat((hexValue & 0x00FF00) >> 8) / 255.0
            blue = CGFloat(hexValue & 0x0000FF) / 255.0
        case 8:
            red = CGFloat((hexValue & 0xFF000000) >> 24) / 255.0
            green = CGFloat((hexValue & 0x00FF0000) >> 16) / 255.0
            blue = CGFloat((hexValue & 0x0000FF00) >> 8) / 255.0
            mAlpha = CGFloat(hexValue & 0x000000FF) / 255.0
        default:
            break
        }
        self.init(red: red, green: green, blue: blue, alpha: mAlpha)
    }

    //获取各个颜色组件值
    func colorElements() -> (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        self.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (red, green, blue, alpha)
    }
}
