import Foundation

/// A language choice belongs to Peakmon. It never changes the system's AppleLanguages.
enum AppLanguage: String, CaseIterable {
    case zh, en, ja, ko

    static let system: AppLanguage = {
        let preferred = Bundle.main.preferredLocalizations.first ?? Locale.preferredLanguages.first ?? "en"
        return AppLanguage(rawValue: String(preferred.prefix(2))) ?? .en
    }()

    // Cache the language bundles rather than resolving paths for each sampling tick.
    private static let bundles: [AppLanguage: Bundle] = {
        var result: [AppLanguage: Bundle] = [:]
        for language in allCases {
            let code = language == .zh ? "zh-Hans" : language.rawValue
            if let url = Bundle.main.url(forResource: code, withExtension: "lproj") {
                result[language] = Bundle(url: url)
            }
        }
        return result
    }()

    func localized(_ key: String) -> String {
        let bundle = Self.bundles[self] ?? Self.bundles[.en] ?? .main
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }
}
