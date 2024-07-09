# IAPManager

[![CI Status](https://img.shields.io/travis/maningx/IAPManager.svg?style=flat)](https://travis-ci.org/maningx/IAPManager)
[![Version](https://img.shields.io/cocoapods/v/IAPManager.svg?style=flat)](https://cocoapods.org/pods/IAPManager)
[![License](https://img.shields.io/cocoapods/l/IAPManager.svg?style=flat)](https://cocoapods.org/pods/IAPManager)
[![Platform](https://img.shields.io/cocoapods/p/IAPManager.svg?style=flat)](https://cocoapods.org/pods/IAPManager)

## Example

To run the example project, clone the repo, and run `pod install` from the Example directory first.

## Change Log

11.4.0
IAPManager 解耦 [rc, adapty, superwall]

11.2.24
修复 Statsig 平台漏发 OB Paywall 相关事件的 Bug

11.2.23
接入 Statsig 平台


2024/3/1
更新11.2.16，更新RC库10.0.25，引入package购买方式。

2023/9/4
11.1.6
更新RC库版本10.0.15，优化代码结构，整理通用属性和接口。

2023/6/15
11.0.26
更新RC库版本10.0.12.

11.0.18
1. 更新自定义检测events，用于监测restore失败的用户本地收据状况.

11.0.17
1. 拆分superwall和revenue cat字库。默认引入全部子库，对不需要集成superwall的项目，只需引入'IAPManager/rc'子库即可.

11.0.16
1. 整理events相关代码，统一改为SubscriptionViewEventsProtocol协议管理，外部兜底的paywall，遵循该协议后，调用相关方法即可发送统一的订阅相关的events，无需另外再自行书写，保证使用该库的events发送接口统一。
    通常情况下，外部兜底的paywall，只有paywall_viewed和paywall_closed这两种情况才会调用sendPaywallTrigerEvent方法，选择的eventsType也会与之对应；其他订阅相关的events，都已统一封装发送。
⚠️注意：如果需要订阅完成后刷新页面，可在需要刷新UI的页面，添加RCManager.NotiType中的needUpdatePurchaseState通知，监听订阅交易是否完成。

## Requirements

## Installation

IAPManager is available through [CocoaPods](https://cocoapods.org). To install
it, simply add the following line to your Podfile:

```ruby
pod 'IAPManager'
```

## Author

maningx, ning.ma@smalltreemedia.com

## License

IAPManager is available under the MIT license. See the LICENSE file for more info.
