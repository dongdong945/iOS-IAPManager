//
//  AppDelegate.swift
//  IAPManager
//
//  Created by maningx on 02/02/2023.
//  Copyright (c) 2023 maningx. All rights reserved.
//

import UIKit
import IAPManager

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?


    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplicationLaunchOptionsKey: Any]?) -> Bool {
        // Override point for customization after application launch.

        //使用all模块
//        IAPManager.shared.config { accessConfigDict, uiConfigDict in
//            accessConfigDict[.superWallkey] = "pk_5366e1df4fc4c433af6f715ac2b014826689ce9dc58f5410"
//            accessConfigDict[.superWallDataCollectionEnable] = "false"
//            accessConfigDict[.superWallLocaleIdentifier] = "es"
//            accessConfigDict[.revenueCatIdentify] = "premium_access"
//            accessConfigDict[.revenueCatPublicKey] = "appl_xZUmFwKXrdogbmaQkRmZcRcjPtU"
//            accessConfigDict[.revenueCatUserID] = "oog_user_5410"
//            uiConfigDict[.superWallBgColorKey] = UIColor(white: 0, alpha: 0.5)
//            uiConfigDict[.superWallLodingColorKey] = UIColor.lightGray
//        } completion: { err in
//            //
//        }
        IAPManager.config(sdk: .rc) { iapConfig in
            iapConfig.iapPlacements = ["onboarding", "standard", "banner"]
            
            iapConfig.iapPublicKey = "appl_xZUmFwKXrdogbmaQkRmZcRcjPtU"
            iapConfig.iapIdentify = "premium_access"
            iapConfig.iapWebIdentify = "premium_access_stripe"
            
            iapConfig.iapPaywallPublicKey = "pk_5366e1df4fc4c433af6f715ac2b014826689ce9dc58f5410"
            iapConfig.iapPaywallDataCollectionEnable = true
            iapConfig.iapPaywallLocaleIdentifier = "en"
            
            iapConfig.iapPaywallProperty = [
                "noti": true
            ]
        } completion: { err in
            //
        }
        
        IAPManager.shared.enablePassivePaywall { result in
            
        } restoreHandler: { result in
            
        } isSubscribedHandler: {
            return false
        }


//        IAPManager.shared.enablePassivePaywall { result in
//            
//        } restoreHandler: { result in
//            
//        } isSubscribedHandler: {
//            return false
//        }

        return true
    }

    func applicationWillResignActive(_ application: UIApplication) {
        // Sent when the application is about to move from active to inactive state. This can occur for certain types of temporary interruptions (such as an incoming phone call or SMS message) or when the user quits the application and it begins the transition to the background state.
        // Use this method to pause ongoing tasks, disable timers, and throttle down OpenGL ES frame rates. Games should use this method to pause the game.
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
        // If your application supports background execution, this method is called instead of applicationWillTerminate: when the user quits.
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Called as part of the transition from the background to the inactive state; here you can undo many of the changes made on entering the background.
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Restart any tasks that were paused (or not yet started) while the application was inactive. If the application was previously in the background, optionally refresh the user interface.
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Called when the application is about to terminate. Save data if appropriate. See also applicationDidEnterBackground:.
    }


}

