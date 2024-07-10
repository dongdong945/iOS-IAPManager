# CHANGELOG

The changelog for `IAPManager`. Also see the [releases](https://github.com/retro-labs/iOS-IAPManager.git) on GitHub.

## 11.4.0

### Breaking Changes

 - 解耦 [rc, adapty, superwall]
 - 主工程调用只能使用IAPManager的方法，不能包含任何 rc adapty superwall的引用或者代码
 - 初始化方法`config`改为静态方法
 - 统一方法名字。购买方法统一为 `purchase` 恢复方法统一为 `restore`
 - 废除通过 `offerid`, `paywallid` 获取商品列表的方法
 - 增加当监听到网络变化的时候，可以调用`reload`方法缓存配置
 - 增加使用 `placementid`获取商品列表的同步方法（在SDK初始化的时候获取配置的商品并缓存）
 - 增加使用 `placementid`获取offer或者paywall的方法`getOfferingOrPaywall`
 - 给offer或者paywall增加获取商品列表的方法`getProductList`,针对adapty平台额外增加了`logShow`方法和`remoteConfig`属性

