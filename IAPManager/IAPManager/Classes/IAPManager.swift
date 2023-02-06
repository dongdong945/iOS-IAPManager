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

    //开发调试时是否直接设置为会员
    public var debugCloseIap = false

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

    public enum AccessKeys: String {
        case superWallkey
        case revenueCatIdentify
        case revenueCatPublicKey
    }

    private var isInitialized = false

    private var superWall: SuperWall.Interface?

    /// 优先级最高的基础配置，初始化时必须优先调用
    /// - Parameter block: 各自的配置信息，必须实现
    public func config(_ block: ((_ acInfo: inout [AccessKeys: String]) -> Void)) {
        var info = [AccessKeys: String]()
        block(&info)

        assert(info.keys.count > 0, "IAPManager not config.")
        info.keys.forEach { key in
            assert(info[key]?.isEmpty == false, "\(key.rawValue) not config.")
        }

        SuperWall.configAPI(key: info[.superWallkey] ?? "")

        RCManager.shared.buildConfig { acInfo in
            acInfo.identify = info[.revenueCatIdentify] ?? ""
            acInfo.publicKey = info[.revenueCatPublicKey] ?? ""
        }

        isInitialized = true
    }

    ///  常规方式触发弹出SuperWall
    /// - Parameters:
    ///   - viewController: 弹出Superwall的viewController
    ///   - triger: 触发弹出的条件，通常在superwall控制台配置
    ///   - fromPage: 触发弹出的统计事件名称
    ///   - userProperty: 用户自定义收集传递的参数字典
    ///   - buyHandle: 点击SuperWall进行购买操作的回调block，相关参数：
    ///   isBuySucess: 购买操作是否执行成功；
    ///   isActive: 是否处于订阅有效期；
    ///   error: 购买过程中出现的错误；
    ///   userCancel: 是否是用户手动取消购买操作；
    ///   firstDate: 用户第一次使用RevenueCat的日期
    ///   - restoreHandle: 点击SuperWall进行恢复购买操作的回调block，相关参数：
    ///   isBuySucess: 购买操作是否执行成功；
    ///   isActive: 是否处于订阅有效期；
    ///   error: 购买过程中出现的错误；
    ///   userCancel: 是否是用户手动取消购买操作；
    ///   firstDate: 用户第一次使用RevenueCat的日期
    ///   - showHandle: 弹出Superwall后的回调block，相关参数：paywall: 展示的Superwall页面
    ///   - dismissHandle: Superwall消失后的回调block
    ///   - errorHandle: 弹出Superwall过程中出现的错误，相关参数：error: 错误信息
    public func popUpRegular(viewController: UIViewController,
                      triger: String,
                      fromPage: String,
                      userProperty: [String: Any] = [:],
                      buyHandle: ((_ isBuySucess: Bool,
                                   _ isActive:Bool,
                                   _ error: NSError?,
                                   _ userCancel:Bool,
                                   _ firstDate:Date?) -> ())? = nil,
                      restoreHandle: ((_ isBuySucess: Bool,
                                       _ isActive:Bool,
                                       _ error: NSError?,
                                       _ userCancel:Bool,
                                       _ firstDate:Date?) -> ())? = nil,
                      showHandle: ((_ paywall: SuperWall.Interface.PaywallModel?) -> Void)? = nil,
                      dismissHandle: (()->())? = nil,
                      errorHandle: ((_ err: Error?) -> Void)? = nil) {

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
    }

    ///  通过Events方式触发弹出SuperWall
    /// - Parameters:
    ///   - name: Events名称
    ///   - params: Events参数
    ///   - userProperty: 用户自定义收集传递的参数字典
    ///   - buyHandle: 点击SuperWall进行购买操作的回调block，相关参数：
    ///   isBuySucess: 购买操作是否执行成功；
    ///   isActive: 是否处于订阅有效期；
    ///   error: 购买过程中出现的错误；
    ///   userCancel: 是否是用户手动取消购买操作；
    ///   firstDate: 用户第一次使用RevenueCat的日期
    ///   - restoreHandle: 点击SuperWall进行恢复购买操作的回调block，相关参数：
    ///   isBuySucess: 购买操作是否执行成功；
    ///   isActive: 是否处于订阅有效期；
    ///   error: 购买过程中出现的错误；
    ///   userCancel: 是否是用户手动取消购买操作；
    ///   firstDate: 用户第一次使用RevenueCat的日期
    ///   - showHandle: 弹出Superwall后的回调block，相关参数：paywall: 展示的Superwall页面
    ///   - dismissHandle: Superwall消失后的回调block
    ///   - errorHandle: 弹出Superwall过程中出现的错误，相关参数：error: 错误信息
    public func popUpByEvent<T: FIREventSendable>(name: T,
                                           params: [T.Parameter: Any],
                                           userProperty: [String: Any] = [:],
                                           buyHandle: ((_ isBuySucess: Bool,
                                                        _ isActive:Bool,
                                                        _ error: NSError?,
                                                        _ userCancel:Bool,
                                                        _ firstDate:Date?) -> ())? = nil,
                                           restoreHandle: ((_ isBuySucess: Bool,
                                                            _ isActive:Bool,
                                                            _ error: NSError?,
                                                            _ userCancel:Bool,
                                                            _ firstDate:Date?) -> ())? = nil,
                                           showHandle: ((_ paywall: SuperWall.Interface.PaywallModel?) -> Void)? = nil,
                                           dismissHandle: (()->())? = nil,
                                           errorHandle: ((_ err: Error?) -> Void)? = nil) {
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
        guard isInitialized else {
            assert(false, "IAPManager not initialized.")
            return self
        }

        guard debugCloseIap == false else { return self }

        guard SuperWall.canTrigger() else { return self }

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
        guard isInitialized else {
            assert(false, "IAPManager not initialized.")
            return self
        }

        guard debugCloseIap == false else { return self }

        guard SuperWall.canTrigger() else { return self }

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
    public func configPaywallUI(_ bgColor: UIColor = UIColor(white: 0, alpha: 0.5),
                                _ loadingColor: UIColor = UIColor(hexStr: "#612C8A", alpha: 1)) -> Self {
        guard isInitialized else {
            assert(false, "IAPManager not initialized.")
            return self
        }

        assert(superWall != nil, "paywall not setUp.")

        superWall?.loadingConfig{ cfg in
            cfg.bgColor = bgColor
            cfg.loadingColor = loadingColor
        }
        return self
    }

    /// 检查当前的订阅状态
    /// - Returns: IAPManager实例
    @discardableResult
    public func checkSubscriptionState() -> Self {
        guard isInitialized else {
            assert(false, "IAPManager not initialized.")
            return self
        }

        assert(superWall != nil, "paywall not setUp.")

        superWall?.isSubscription{
            return RCManager.shared.isActive
        }
        return self
    }

    ///  执行购买
    /// - Parameter buyHandle: 点击paywall进行购买操作的callback
    ///   - isBuySucess: 购买操作是否执行成功；
    ///   - isActive: 是否处于订阅有效期；
    ///   - error: 购买过程中出现的错误；
    ///   - userCancel: 是否是用户手动取消购买操作；
    ///   - firstDate: 用户第一次使用RevenueCat的日期
    /// - Returns: IAPManager实例
    @discardableResult
    public func purchase(buyHandle: ((_ isBuySucess: Bool,
                                          _ isActive:Bool,
                                          _ error: NSError?,
                                          _ userCancel:Bool,
                                          _ firstDate:Date?) -> ())? = nil) -> Self {
        guard isInitialized else {
            assert(false, "IAPManager not initialized.")
            return self
        }

        assert(superWall != nil, "paywall not setUp.")

        superWall?.buyProduct({ paywall, product, complete in

            if let buyProduct = product {
                RCManager.shared.purchases(product: buyProduct) { isBuySucess, isActive, error, userCancel, firstDate in
                    DispatchQueue.main.async {
                        defer {
                            buyHandle?(isBuySucess, isActive, error, userCancel, firstDate)
                        }

                        if userCancel{
                            complete?(false)
                            return
                        }

                        if let resultError = error, resultError.localizedDescription.count > 0 {
                            //TODO: - show Network/Result ErrorAlert
                            complete?(false)
                        } else {
                            if isBuySucess || isActive {
                                complete?(true)
                            } else {
                                complete?(false)
                            }
                        }
                    }
                }
            }else {
                buyHandle?(false, false, PublicError(domain: ErrorCode.errorDomain, code: (ErrorCode(rawValue: 5) as? NSError)?.code ?? 0, userInfo: nil), false, nil)
                complete?(false)
            }

        })

        return self
    }

    ///  执行恢复购买
    /// - Parameter restoreHandle: 点击paywall进行恢复购买操作的callback
    ///   - isBuySucess: 购买操作是否执行成功；
    ///   - isActive: 是否处于订阅有效期；
    ///   - error: 购买过程中出现的错误；
    ///   - userCancel: 是否是用户手动取消购买操作；
    ///   - firstDate: 用户第一次使用RevenueCat的日期
    /// - Returns: IAPManager实例
    @discardableResult
    public func restore(restoreHandle: ((_ isBuySucess: Bool,
                                          _ isActive:Bool,
                                          _ error: NSError?,
                                          _ userCancel:Bool,
                                          _ firstDate:Date?) -> ())? = nil) -> Self {
        guard isInitialized else {
            assert(false, "IAPManager not initialized.")
            return self
        }

        assert(superWall != nil, "paywall not setUp.")

        superWall?.restored{ paywall, complete in
            RCManager.shared.restore { isBuySucess, isActive, error, userCancel, firstDate in
                complete?(isActive)
                restoreHandle?(isBuySucess, isActive, error, userCancel, firstDate)
            }
        }
        return self
    }

    ///  弹出paywall后的设置
    /// - Parameter showHandle: 弹出paywall后的callback
    ///  - paywall：当前弹出的paywall
    /// - Returns: IAPManager实例
    @discardableResult
    public func show(showHandle: ((_ paywall: SuperWall.Interface.PaywallModel?) -> Void)? = nil) -> Self {
        guard isInitialized else {
            assert(false, "IAPManager not initialized.")
            return self
        }

        assert(superWall != nil, "paywall not setUp.")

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
        guard isInitialized else {
            assert(false, "IAPManager not initialized.")
            return self
        }

        assert(superWall != nil, "paywall not setUp.")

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
        guard isInitialized else {
            assert(false, "IAPManager not initialized.")
            return self
        }

        assert(superWall != nil, "paywall not setUp.")

        superWall?.error { err in
            //TODO: - showErrorAlert
            errorHandle?(err)
        }
        return self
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
