//
//  SuperWall+Interface.swift
//  SuperWall
//
//  Created by chaichai on 2022/12/5.
//

import Foundation
import StoreKit

extension SuperPaywall {
    public class Interface {
        var model: PaywallModel?
        
        var event: String = ""
        var param: [String: Any]?
        
        var jsObjectAdapter: String?
        
        var isSubscribed: (() -> Bool)?
        var paywallError: ((_ err: Error?) -> Void)?
        var paywallSkip: ((_ reason: String) -> Void)?
        var paywallShow: ((_ paywall: PaywallModel?) -> Void)?
        var paywallHide: ((_ paywall: PaywallModel?, _ force: Bool) -> Void)?
        var paywallDidHide: ((_ paywall: PaywallModel?, _ force: Bool) -> Void)?
        var paywallBuy: ((_ paywall: PaywallModel?, _ product: SKProduct?, _ cbk: ((PurchaseResult) -> Void)?) -> Void)?
        var paywallRestored: ((_ paywall: PaywallModel?, _ cbk: ((Error?) -> Void)?) -> Void)?
        var paywallOpenLink: ((_ url: URL) -> Void)?
        var paywallOpenScheme: ((_ url: URL) -> Void)?
        var loadingStyle: ((_ cfg: inout PaywallLockConfig) -> Void)?
        var paywallCustomAction: ((_ name: String) -> Void)?

        func clone(withTrigger name: String) -> Interface {
            let res = Interface()
            res.model               = model
            res.event               = name
            res.param               = param
            res.jsObjectAdapter     = jsObjectAdapter
            res.isSubscribed        = isSubscribed
            res.paywallError        = paywallError
            res.paywallShow         = paywallShow
            res.paywallHide         = paywallHide
            res.paywallBuy          = paywallBuy
            res.paywallRestored     = paywallRestored
            res.paywallOpenLink     = paywallOpenLink
            res.paywallOpenScheme   = paywallOpenScheme
            res.loadingStyle        = loadingStyle
            res.paywallCustomAction = paywallCustomAction
            return res
        }
        
        func reset() {
            model = nil
            jsObjectAdapter = nil
            isSubscribed = nil
            paywallError = nil
            paywallShow = nil
            paywallHide = nil
            paywallDidHide = nil
            paywallBuy = nil
            paywallRestored = nil
            paywallOpenLink = nil
            loadingStyle = nil
        }
        
        deinit {
            print("SuperWall Interface dealloc")
        }
    }
}
