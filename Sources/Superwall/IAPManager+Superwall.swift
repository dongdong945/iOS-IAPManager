//
//  IAPManager+Adapt.swift
//  IAPManager
//
//  Created by chai chai on 2024/7/8.
//

import Foundation

extension IAPManager {
    public enum IAPSWError: Error {
        case other
        case holdout(String)
    }   
}
