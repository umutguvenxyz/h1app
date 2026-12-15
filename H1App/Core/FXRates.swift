import Foundation

/// TCMB (Türkiye Cumhuriyet Merkez Bankası) gösterge niteliğindeki USD döviz alış kuru.
/// Kaynak: https://www.tcmb.gov.tr/kurlar/YYYYMM/DDMMYYYY.xml — kimlik gerektirmez, yalnızca tarih gönderilir.
/// Hafta sonu / tatil günlerinde bülten olmadığından önceki iş gününün kuru kullanılır.
/// Geçmiş kurlar değişmediği için cihazda kalıcı önbelleğe alınır (kişisel veri değil).
actor FXRates {
    static let shared = FXRates()

    struct Rate: Codable, Hashable {
        let value: Double        // 1 USD = value TL
        let bulletin: String     // kurun alındığı bülten tarihi (yyyy-MM-dd)
    }

    private static let defaultsKey = "fx.tcmb.usd.v1"
    private var cache: [String: Rate]
    private var inFlight: [String: Task<Rate?, Never>] = [:]

    private static let tz = TimeZone(identifier: "Europe/Istanbul")!

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let pathFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "yyyyMM/ddMMyyyy"
        return f
    }()

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let dict = try? JSONDecoder().decode([String: Rate].self, from: data) {
            cache = dict
        } else {
            cache = [:]
        }
    }

    static func key(_ date: Date) -> String { keyFormatter.string(from: date) }

    /// Verilen günün USD/TL kuru (o gün bülten yoksa geriye doğru en yakın iş günü).
    func usdTry(on date: Date) async -> Rate? {
        let day = min(date, Date())
        let key = Self.key(day)
        if let hit = cache[key] { return hit }
        if let running = inFlight[key] { return await running.value }

        let task = Task<Rate?, Never> { await Self.fetchNearest(onOrBefore: day) }
        inFlight[key] = task
        let rate = await task.value
        inFlight[key] = nil

        // Bugünün ve son iki günün sonucu kalıcı yazılmaz (bülten henüz yayınlanmamış olabilir).
        if let rate, Date().timeIntervalSince(day) > 2 * 86_400 {
            cache[key] = rate
            if let data = try? JSONEncoder().encode(cache) {
                UserDefaults.standard.set(data, forKey: Self.defaultsKey)
            }
        }
        return rate
    }

    private static func fetchNearest(onOrBefore day: Date) async -> Rate? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        for back in 0..<10 {
            guard !Task.isCancelled,
                  let d = cal.date(byAdding: .day, value: -back, to: day) else { return nil }
            let weekday = cal.component(.weekday, from: d)
            if weekday == 1 || weekday == 7 { continue }   // Pazar / Cumartesi: bülten yok
            if let v = await fetch(path: pathFormatter.string(from: d)) {
                return Rate(value: v, bulletin: keyFormatter.string(from: d))
            }
        }
        return nil
    }

    private static func fetch(path: String) async -> Double? {
        guard let url = URL(string: "https://www.tcmb.gov.tr/kurlar/\(path).xml") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("H1App", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let xml = String(data: data, encoding: .utf8) else { return nil }
        return parseUSDBuying(xml)
    }

    /// <Currency ... Kod="USD" ...> … <ForexBuying>34.1234</ForexBuying>
    static func parseUSDBuying(_ xml: String) -> Double? {
        guard let start = xml.range(of: "Kod=\"USD\"") else { return nil }
        let tail = xml[start.upperBound...]
        guard let open = tail.range(of: "<ForexBuying>"),
              let close = tail.range(of: "</ForexBuying>", range: open.upperBound..<tail.endIndex) else { return nil }
        let raw = tail[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)
        guard let v = Double(raw.replacingOccurrences(of: ",", with: ".")), v > 0 else { return nil }
        return v
    }
}
