import Foundation

/// Ülke listesi, bayraklar ve yerelleştirilmiş adlar (Foundation'ın ISO 3166 verisinden).
enum Countries {
    /// Cihazın bölgesi (ör. "TR", "US"). Geçersizse "US".
    static var deviceRegion: String {
        let id = Locale.current.region?.identifier.uppercased() ?? "US"
        return isValid(id) ? id : "US"
    }

    static func isValid(_ code: String) -> Bool {
        code.count == 2 && code.allSatisfy { $0.isASCII && $0.isLetter }
    }

    static func flag(_ code: String) -> String {
        guard isValid(code) else { return "🏳️" }
        return code.uppercased().unicodeScalars
            .compactMap { UnicodeScalar(127_397 + $0.value) }
            .map(String.init)
            .joined()
    }

    static func name(_ code: String) -> String {
        AppLanguage.current.locale.localizedString(forRegionCode: code) ?? code
    }

    private static var cache: [AppLanguage: [String]] = [:]

    /// Tüm ülkeler, uygulama dilindeki ada göre sıralı (dil başına bir kez hesaplanır).
    static var all: [String] {
        let lang = AppLanguage.current
        if let hit = cache[lang] { return hit }
        let list = Locale.Region.isoRegions
            .map { $0.identifier.uppercased() }
            .filter { isValid($0) && lang.locale.localizedString(forRegionCode: $0) != nil }
            .sorted { name($0).compare(name($1), locale: lang.locale) == .orderedAscending }
        cache[lang] = list
        return list
    }
}

/// Kullanıcı adı listesini ayrıştırır (virgül, boşluk ya da satırla ayrılmış; @ işareti atılır; tekrarlar elenir).
enum HackerList {
    static func parse(_ raw: String) -> [String] {
        var seen = Set<String>()
        return raw.split(whereSeparator: { $0 == "," || $0 == "\n" || $0 == " " || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "@", with: "") }
            .filter { !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == "." } }
            .filter { seen.insert($0.lowercased()).inserted }
    }
}

/// Ülke başına takip edilen araştırmacı listeleri: ["TR": ["a", "b"], "DE": [...]].
/// HackerOne API'sinde ülke filtresi olmadığı için ülke akışı bu listelerle çalışır.
enum CountryHackers {
    static let key = "countryHackers"

    static func decode(_ raw: String) -> [String: [String]] {
        (try? JSONDecoder().decode([String: [String]].self, from: Data(raw.utf8))) ?? [:]
    }

    static func encode(_ dict: [String: [String]]) -> String {
        (try? JSONEncoder().encode(dict)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    /// Eski sürümlerdeki tek "Türk hacker listesi"ni yeni yapıya taşır.
    static func migrateIfNeeded() {
        let ud = UserDefaults.standard
        if ud.string(forKey: key) == nil {
            let old = HackerList.parse(ud.string(forKey: SettingsKey.trHackers) ?? "")
            if !old.isEmpty {
                ud.set(encode(["TR": old]), forKey: key)
                if ud.string(forKey: SettingsKey.feedCountry) == nil { ud.set("TR", forKey: SettingsKey.feedCountry) }
            } else {
                ud.set("{}", forKey: key)
            }
        }
        switch ud.string(forKey: SettingsKey.defaultScope) {
        case "Dünya": ud.set(FeedScope.world.rawValue, forKey: SettingsKey.defaultScope)
        case "Türkiye": ud.set(FeedScope.country.rawValue, forKey: SettingsKey.defaultScope)
        default: break
        }
    }
}
