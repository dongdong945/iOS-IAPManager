//
//  ProductItem.swift
//  Subscription
//
//  Created by Neil on 2022/9/15.
//

import Foundation

struct ProductItem {
    enum Period {
        case weekly
        case monthly
        case quarterly
        case yearly
        case daily

        var title: String {
            switch self {
                case .weekly: return "weekly"
                case .monthly: return "monthly"
                case .quarterly: return "quarterly"//3 months
                case .yearly: return "yearly"
                case .daily: return "daily"
            }
        }
    }

    var id: String = ""
    var price: Double = 0
    var priceString: String = ""
    var period: Period = .monthly
    var freeTrialDays: Int = 7
    var isBestValue = false
    var currencyCode: String = "$"
    
    
    var weeklyPrice: Double {
        switch period {
            case .weekly: return price
            case .monthly: return price / 4
            case .quarterly: return price / 12
            case .yearly: return price / 53
            case .daily: return price * 7
        }
    }
    
    var currencySymbol: String {
        return Locale.current.localizedCurrencySymbol(forCurrencyCode: self.currencyCode) ?? "$"
    }
}


extension Locale {
    func localizedCurrencySymbol(forCurrencyCode currencyCode: String) -> String? {
        guard let languageCode = languageCode, let regionCode = regionCode else { return nil }

        /*
         Each currency can have a symbol ($, £, ¥),
         but those symbols may be shared with other currencies.
         For example, in Canadian and American locales,
         the $ symbol on its own implicitly represents CAD and USD, respectively.
         Including the language and region here ensures that
         USD is represented as $ in America and US$ in Canada.
        */
        let components: [String: String] = [
            NSLocale.Key.languageCode.rawValue: languageCode,
            NSLocale.Key.countryCode.rawValue: regionCode,
            NSLocale.Key.currencyCode.rawValue: currencyCode,
        ]

        let identifier = Locale.identifier(fromComponents: components)

        return Locale(identifier: identifier).currencySymbol
    }
}
