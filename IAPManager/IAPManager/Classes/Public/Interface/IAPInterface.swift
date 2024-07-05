//
//  IAPInterface.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/4.
//

import Foundation
import FIREvents
import RC

public typealias IAPError = NSError

public protocol IAPManagerInterface {
    
    static var shared: Self { get }
    
    var iapNotificationType: any IAPNotification.Type { get }
    
    ///初始化
    func iapInitialize(configParams: IAPConfiguration, completion: ((IAPError?) -> Void)?)
    
}


