//
//  SuperWall+Delegate.swift
//  SuperWall
//
//  Created by chaichai on 2022/12/5.
//

import Foundation
import SuperwallKit
import StoreKit
import WebKit

internal extension SuperPaywall {
    class Delegate: NSObject {
        let jsKey = "SuperPaywallDelegateJsCallSwift"
        /// 是否准备好Paywall
        var isReady: Bool {
            if paywallFinishLoadCount <= 0 {
                return false
            }
            if paywallFinishLoadCount >= paywallStartLoadCount {
                return true
            }
            return false
        }
        ///开始加载
        private var paywallStartLoadCount = 0
        ///完成加载
        private var paywallFinishLoadCount = 0
        
        private(set) var curInterface: Interface?

        private(set) var defaultInterface: SuperPaywall.PassiveInterface?
        
        internal static let shared = Delegate()

        internal var autoDismiss = false
        
        private override init() { }

        private var regWebs = [WKWebView]()
        
        internal var eventsTracker: ((_ name: String, _ param: [String: Any]) -> Void)?
        
        internal func configPassiveInterface(_ item: SuperPaywall.PassiveInterface) {
            defaultInterface = item
        }
        /// 创建接口
        func createInterface() -> Interface? {
            let res = Interface()
            curInterface = res
            return res
        }

        /// 销毁接口
        func destroyInterface(_ cleanup: Bool = true) {
            curInterface?.reset()
            if cleanup {
                curInterface = nil
            }
        }

        func purchase(product: SKProduct, block: @escaping (Interface.PurchaseResult) -> Void) {
            if curInterface?.paywallBuy != nil {
                LoadingView.show()
                curInterface?.paywallBuy?(curInterface?.model, product, block)
            } else {
                if defaultInterface != nil {
                    LoadingView.show()
                }
                defaultInterface?.paywallBuy(product, block)
            }
        }

        func restorePurchases(completion: @escaping (Error?) -> Void) {
            if curInterface?.paywallRestored != nil {
                LoadingView.show()
                
                curInterface?.paywallRestored?(curInterface?.model, completion)
            } else {
                if defaultInterface != nil {
                    LoadingView.show()
                }
                defaultInterface?.paywallRestored(completion)
            }
        }

        func isUserSubscribed() -> Bool {
            if curInterface != nil {
                return curInterface?.isSubscribed?() ?? false
            } else {
                return defaultInterface?.paywallIsSubscribed?() ?? false
            }
        }

        
    }
}

extension SuperPaywall.Delegate: PurchaseController {
    func purchase(product: SKProduct) async -> SuperwallKit.PurchaseResult {
        return await withCheckedContinuation { continuation in
            self.purchase(product: product) { result in
                let res: SuperwallKit.PurchaseResult
                switch result {
                    case .succeed:
                        res = .purchased
                        Superwall.shared.dismiss()
                    case .cancelled:
                        res = .cancelled
                    case .failed(let err):
                        res = .failed(err)
                }
                SuperPaywall.LoadingView.dismiss()
                continuation.resume(returning: res)
            }
        }
    }
    
    func restorePurchases() async -> SuperwallKit.RestorationResult {
        return await withCheckedContinuation { continuation in
            self.restorePurchases { error in
                let res: SuperwallKit.RestorationResult
                if let e = error {
                    res = .failed(e)
                } else {
                    res = .restored
                    Superwall.shared.subscriptionStatus = .active
                    Superwall.shared.dismiss()
                }
                SuperPaywall.LoadingView.dismiss()
                continuation.resume(returning: res)
            }
        }
    }
    
}

extension SuperPaywall.Delegate: SuperwallDelegate {
    
    /// 处理关闭Paywall展示下一个Paywall连续展示的逻辑
    /// - Parameter action: superwall后台配置的customAction【"next=onboarding.video"】
    /// - Returns: 下一个paywall的compain
    private func needHandleNextPaywall(action: String) -> String? {
        if let ran = action.range(of: "next="), ran.lowerBound == action.startIndex {
            let pw = String(action[ran.upperBound...])
            return pw
        }
        return nil
    }
    
    func handleCustomPaywallAction(withName name: String) {
        
        if curInterface?.paywallCustomAction != nil {
            curInterface?.paywallCustomAction?(name)
        } else {
            defaultInterface?.paywallCustomAction?(name)
        }
    }
    
    func willDismissPaywall(withInfo paywallInfo: PaywallInfo) {
        
        if let interface = curInterface {
            interface.paywallHide?(interface.model, paywallInfo.closeReason == .manualClose)
        } else {
            defaultInterface?.paywallHide?(.init(name: paywallInfo.name, products: paywallInfo.productIds), paywallInfo.closeReason == .manualClose)
        }
        
        guard let vc = Superwall.shared.presentedViewController else {
            return
        }
        guard let web = vc.view.subviews.compactMap({ $0 as? WKWebView}).first else {
            return
        }
        web.evaluateJavaScript("web_reload()")
    }
    
    func didDismissPaywall(withInfo paywallInfo: PaywallInfo) {
        if let interface = curInterface {
            interface.paywallDidHide?(interface.model, paywallInfo.closeReason == .manualClose)
            if paywallInfo.closeReason != .forNextPaywall {
                destroyInterface()
            }
        }
    }
    
    func willPresentPaywall(withInfo paywallInfo: PaywallInfo) {
        
        if let interface = curInterface {
            interface.model = .init(name: paywallInfo.name, products: paywallInfo.productIds)
            interface.paywallShow?(interface.model)
        } else {
            defaultInterface?.paywallShow?(.init(name: paywallInfo.name, products: paywallInfo.productIds))
        }
        
        if curInterface == nil,
           let b = defaultInterface?.paywallIsSubscribed?() {
            Superwall.shared.subscriptionStatus = b ? .active : .inactive
        }
        
        let paramS: String
        if let tmpStr = curInterface?.jsObjectAdapter {
            paramS = tmpStr
        } else {
            paramS = ""
        }
        if let vc = Superwall.shared.presentedViewController {
            vc.view.backgroundColor = .clear
            vc.view.subviews.forEach { v in
                v.backgroundColor = .clear
                if let web = v as? WKWebView {
                    web.scrollView.isScrollEnabled = false
                    let js =
"""
var injectedSwiftString = "\(paramS)"
function swiftCallback(obj) {
    window.webkit.messageHandlers.SuperPaywallDelegateJsCallSwift.postMessage(obj)
}
pageShow()
"""
                    web.evaluateJavaScript(js)
                    if regWebs.contains(web) == false {
                        web.configuration.userContentController.add(self, name: self.jsKey)
                        regWebs.append(web)
                    }
                } else {
                    // 移除加载骨架屏
                    let s = String(describing: type(of: v))
                    if s == "ShimmerView" {
                        v.alpha = 0.0
                        v.isHidden = true
                    }
                }
            }
        }
    }
    
    func didPresentPaywall(withInfo paywallInfo: PaywallInfo) {
        SuperPaywall.clearPrelpadTriggers()
    }
    /// Called when the user opens a URL by selecting an element on your paywall that has a `data-pw-open-url` tag.
    ///
    /// - Parameter url: The URL to open
    func paywallWillOpenURL(url: URL) {
        if curInterface?.paywallOpenLink != nil {
            curInterface?.paywallOpenLink?(url)
        } else {
            defaultInterface?.paywallOpenLink?(url)
        }
    }

    /// Called when the user taps a deep link in your paywall.
    ///
    /// - Parameter url: The deep link URL to open
    func paywallWillOpenDeepLink(url: URL) {
        if curInterface?.paywallOpenScheme != nil {
            curInterface?.paywallOpenScheme?(url)
        } else {
            defaultInterface?.paywallOpenScheme?(url)
        }
    }
    func handleSuperwallEvent(withInfo eventInfo: SuperwallEventInfo) {
        switch eventInfo.event {
            case .paywallWebviewLoadStart:
                paywallStartLoadCount += 1
            case .paywallWebviewLoadComplete:
                paywallFinishLoadCount += 1
            case .subscriptionStart,
                    .freeTrialStart,
                    .nonRecurringProductPurchase,
                    .transactionStart,
                    .transactionAbandon,
                    .transactionFail,
                    .transactionRestore,
                    .transactionComplete,
                    .paywallClose,
                    .paywallDecline,
                    .paywallOpen,
                    .surveyResponse:
                if eventsTracker != nil {
                    let name = "SW " + eventInfo.event.description
                    let param = eventInfo.params
                    eventsTracker?(name, param)
                }
            default:
                break
        }
    }
}

extension SuperPaywall.Delegate: WKScriptMessageHandler {
    
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == self.jsKey else {
            return
        }
        let data = message.body
        var str: String?
        if let s = data as? String {
            str = s
        } else if let s = data as? [String] {
            str = s.joined(separator: ",")
        } else if let s = data as? [String: String] {
            if let d = try? JSONEncoder().encode(s) {
                str = String(data: d, encoding: .utf8)
            }
        }
        guard let res = str else { return }
        
        if curInterface?.paywallCustomAction != nil {
            curInterface?.paywallCustomAction?(res)
        } else {
            defaultInterface?.paywallCustomAction?(res)
        }
    }
}
