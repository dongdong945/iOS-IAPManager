//
//  ViewController.swift
//  IAPManager
//
//  Created by maningx on 02/02/2023.
//  Copyright (c) 2023 maningx. All rights reserved.
//

import UIKit

import IAPManager

class ViewController: UIViewController {

    private lazy var testBtn: UIButton = {
        let button: UIButton = UIButton(type: UIButton.ButtonType.custom)
        button.setTitle("Test", for: UIControl.State.normal)
        button.setTitleColor(.white, for: UIControl.State.normal)
        button.bounds = CGRectMake(0, 0, 100, 50)
        button.backgroundColor = .green
        button.center = CGPoint(x: UIScreen.main.bounds.size.width/2, y: UIScreen.main.bounds.size.height/2)
        button.isExclusiveTouch = true
        button.addTarget(self, action: #selector(clickTest), for: UIControl.Event.touchUpInside)
        return button
    }()

    @objc func clickTest() {
        IAPManager.shared.popUpRegular(viewController: self, triger: "standard.paywall", paywallSource: .onboarding, userProperty: [:]) { err in
            //
        } buyHandle: { result in
            //
        } restoreHandle: { result in
            //
        } showHandle: { paywall in
            //
        } dismissHandle: {
            //
        }

//        IAPManager.shared.popUpByEvent(name: .paywall_viewed, params: [.product_id:""], userProperty: [:]) { err in
//            //
//        } buyHandle: { result in
//            //
//        } restoreHandle: { result in
//            //
//        } showHandle: { paywall in
//            //
//        } dismissHandle: {
//            //
//        }

    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Do any additional setup after loading the view, typically from a nib.

        IAPManager.shared.config(block: { accessConfigDict, uiConfigDict in
            accessConfigDict[.superWallkey] = "pk_5366e1df4fc4c433af6f715ac2b014826689ce9dc58f5410"
            accessConfigDict[.revenueCatIdentify] = "premium_access"
            accessConfigDict[.revenueCatPublicKey] = "appl_SYNuCImdIlmicoOlvlYecoTDuqy"

            uiConfigDict[.superWallBgColorKey] = UIColor(white: 0, alpha: 0.5)
            uiConfigDict[.superWallLodingColorKey] = UIColor.lightGray
        }, completion: { err in

        }, isSandboxEnv: true)

        self.view.addSubview(testBtn)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // Dispose of any resources that can be recreated.
    }

}

extension ViewController: SubscriptionViewEventsProtocol {
    func test() {
        sendPaywallTrigerEvent(designId: "", productIDs: [], paywallSource: .settings, eventsType: .paywall_closed)
    }
}
