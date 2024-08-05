//
//  ViewController.swift
//  IAPManager
//
//  Created by maningx on 02/02/2023.
//  Copyright (c) 2023 maningx. All rights reserved.
//

import UIKit

import IAPManager
import SuperwallKit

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
        
//        IAPManager.shared.popUpRegular(viewController: self, triger: "onboarding.paywall", paywallSource: .onboarding, paywallType: .onboarding, adaptedJSString: "2024-01-01,143lb,130lb") { err in
//            print(err?.localizedDescription ?? "")
//        }
        
        IAPManager.shared.popUpRegular(
            viewController: self,
            triger: "standard.paywall",
            paywallSource: .onboarding,
            paywallType: .onboarding
        ) { err in
            //
        } buyHandle: { result in
            //
        } restoreHandle: { result in
            //
        } showHandle: { paywall in
            //
        } dismissHandle: { custom in
            print("will dismiss")
        } didDismissHandle: { ctm in
            print("did dismiss")
        }

//        let produs = IAPManager.shared.getProducts(placementID: "onboarding")
//        if produs.count > 0 {
//            IAPManager.shared.purchase(designId: "obpaywall", paywallSource: .onloading, paywallType: .onboarding, product: produs[0]) { res in
//                if res.userCancel {
//                    print("用户取消")
//                } else {
//                    print("订阅", res.isActive ? "成功" : "失败")
//                }
//            }
//        }


    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Do any additional setup after loading the view, typically from a nib.

        self.view.addSubview(testBtn)
        
//        IAPManager.shared.trackSuperwallEvents { name, param in
//            print("\(name): \(param.description)")
//        }
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // Dispose of any resources that can be recreated.
    }

}

extension ViewController: SubscriptionViewEventsProtocol {
    func test() {
        sendPaywallTrigerEvent(designId: "", productIDs: [], paywallSource: .settings, paywallType: .standard ,eventsType: .paywall_closed)
    }
}
