import Foundation

/// Uygulama dili. App Group'ta saklanır ki widget da aynı dili kullansın.
enum AppLanguage: String, CaseIterable, Identifiable {
    case tr, en

    var id: String { rawValue }

    static let key = "app.language"

    static var store: UserDefaults { UserDefaults(suiteName: WidgetSnapshot.appGroup) ?? .standard }

    /// Kullanıcı ilk açılışta dil seçti mi?
    static var isChosen: Bool { store.string(forKey: key) != nil }

    static var current: AppLanguage {
        AppLanguage(rawValue: store.string(forKey: key) ?? "") ?? deviceDefault
    }

    /// Cihaz dili Türkçeyse Türkçe, değilse İngilizce.
    static var deviceDefault: AppLanguage {
        (Locale.preferredLanguages.first ?? "en").hasPrefix("tr") ? .tr : .en
    }

    var locale: Locale { Locale(identifier: self == .tr ? "tr_TR" : "en_US") }

    /// Dilin kendi adıyla yazılışı (dil seçicide her zaman böyle görünür).
    var nativeName: String { self == .tr ? "Türkçe" : "English" }

    var flag: String { self == .tr ? "🇹🇷" : "🇬🇧" }
}

/// Çeviri: kaynak metin Türkçedir; İngilizce seçiliyse sözlükten karşılığı döner.
func L(_ tr: String) -> String {
    AppLanguage.current == .tr ? tr : (Translations.en[tr] ?? tr)
}

/// Biçimli çeviri: `LF("%@ rapor", "\(n)")`. Argümanlar `%@` ile yerleştirilir.
func LF(_ tr: String, _ args: CVarArg...) -> String {
    String(format: L(tr), locale: AppLanguage.current.locale, arguments: args)
}
