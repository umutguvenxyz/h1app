import Foundation

struct H1Credentials: Codable, Equatable {
    var username: String   // API token identifier (HackerOne > Settings > API Token)
    var token: String
}

enum H1Error: LocalizedError {
    case unauthorized(String?)
    case forbidden
    case rateLimited
    case localRateLimit
    case notFound
    case http(Int, String?)
    case decoding
    case network(String)

    var errorDescription: String? {
        switch self {
        case .unauthorized(let d):
            return L("Kimlik doğrulama başarısız (401). API kullanıcı adı / token'ı kontrol et.") + (d.map { "\n\($0)" } ?? "")
        case .forbidden: return L("Bu kaynağa erişim yetkin yok (403).")
        case .rateLimited: return L("HackerOne istek limitine ulaşıldı (429). Biraz bekleyip tekrar dene.")
        case .localRateLimit: return L("Çok fazla istek gönderildi. API kurallarına uymak için bir dakika bekle.")
        case .notFound: return L("Bulunamadı (404).")
        case .http(let code, let d): return LF("Sunucu hatası (%@).", "\(code)") + (d.map { "\n\($0)" } ?? "")
        case .decoding: return L("Sunucu yanıtı okunamadı.")
        case .network(let m): return LF("Ağ hatası: %@", m)
        }
    }
}

/// HackerOne Hacker API istemcisi — sadece okuma (GET) yapar.
/// Limitler: okuma 600 istek/dk. App bu limitin çok altında kalacak şekilde tasarlandı
/// (sayfalama kullanıcı kaydırdıkça, profil yalnızca açılışta / yenilemede yüklenir).
final class H1API {
    private let credentials: H1Credentials
    private let session: URLSession
    private let base = URL(string: "https://api.hackerone.com/v1")!

    init(credentials: H1Credentials) {
        self.credentials = credentials
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    // MARK: Core

    func get(_ path: String, _ query: [URLQueryItem] = []) async throws -> JSONValue {
        // HackerOne okuma limiti 600 istek/dk. Uygulama kendini bunun yarısında durdurur.
        guard RateGuard.shared.allow() else { throw H1Error.localRateLimit }
        // Kapsam uç noktasının ayrı limiti var (50 istek/dk); kendimizi yarısında tutuyoruz.
        if path.hasSuffix("structured_scopes") {
            guard RateGuard.scopes.allow() else { throw H1Error.localRateLimit }
        }
        guard var comps = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw H1Error.network(L("Geçersiz URL"))
        }
        if !query.isEmpty {
            comps.queryItems = query
            // URLComponents '+' karakterini kodlamaz; sunucu onu boşluk sanmasın.
            comps.percentEncodedQuery = comps.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = comps.url else { throw H1Error.network(L("Geçersiz URL")) }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let auth = Data("\(credentials.username):\(credentials.token)".utf8).base64EncodedString()
        req.setValue("Basic \(auth)", forHTTPHeaderField: "Authorization")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            // İptal edilen istek (ekrandan çıkıldı, yenileme yarıda kaldı) hata değildir.
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                throw CancellationError()
            }
            throw H1Error.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw H1Error.network(L("Yanıt yok")) }

        let json = try? JSONDecoder().decode(JSONValue.self, from: data)
        let detail = json?["errors"].array.first?["detail"].string ?? json?["errors"].array.first?["title"].string

        switch http.statusCode {
        case 200..<300:
            guard let json else { throw H1Error.decoding }
            return json
        case 401: throw H1Error.unauthorized(detail)
        case 403: throw H1Error.forbidden
        case 404: throw H1Error.notFound
        case 429: throw H1Error.rateLimited
        default: throw H1Error.http(http.statusCode, detail)
        }
    }

    private func pageQuery(_ page: Int, _ size: Int) -> [URLQueryItem] {
        [URLQueryItem(name: "page[number]", value: String(page)),
         URLQueryItem(name: "page[size]", value: String(size))]
    }

    private func hasNext(_ json: JSONValue) -> Bool {
        json["links"]["next"].string != nil
    }

    // MARK: Hacktivity

    /// GET /hackers/hacktivity — `query` Lucene söz dizimidir (örn. `severity_rating:critical AND disclosed:true`).
    func hacktivity(query: String, sort: String, page: Int, size: Int = 25) async throws -> Page<HacktivityItem> {
        var q = pageQuery(page, size)
        q.append(URLQueryItem(name: "sort", value: sort))
        if !query.isEmpty { q.append(URLQueryItem(name: "queryString", value: query)) }
        let json = try await get("hackers/hacktivity", q)
        return Page(items: json["data"].array.map(HacktivityItem.init(json:)), hasNext: hasNext(json))
    }

    // MARK: Me

    func myReports(page: Int, size: Int = 100) async throws -> Page<MyReport> {
        var q = pageQuery(page, size)
        q.append(URLQueryItem(name: "sort", value: "-submitted_at"))
        let json = try await get("hackers/me/reports", q)
        return Page(items: json["data"].array.map(MyReport.init(json:)), hasNext: hasNext(json))
    }

    /// Tüm raporları sayfa sayfa çeker (güvenlik sınırı: maxPages × 100 rapor).
    func allMyReports(maxPages: Int = 20) async throws -> [MyReport] {
        var all: [MyReport] = []
        var page = 1
        while page <= maxPages {
            let p = try await myReports(page: page)
            all += p.items
            if !p.hasNext || p.items.isEmpty { break }
            page += 1
        }
        return all
    }

    /// Tek raporun tam içeriği. Yalnızca kendi raporların için kullanılır.
    func report(id: String) async throws -> ReportDetail {
        let json = try await get("hackers/reports/\(id)")
        return ReportDetail(json: json)
    }

    func balance() async throws -> Double? {
        let json = try await get("hackers/payments/balance")
        return json["data"]["balance"].double ?? json["balance"].double
    }

    func allEarnings(maxPages: Int = 20) async throws -> [Earning] {
        var all: [Earning] = []
        var page = 1
        while page <= maxPages {
            let json = try await get("hackers/payments/earnings", pageQuery(page, 100))
            let items = json["data"].array.map(Earning.init(json:))
            all += items
            if !hasNext(json) || items.isEmpty { break }
            page += 1
        }
        return all
    }

    // MARK: Programlar

    /// Katılabildiğin programlar (sayfa başına 100; güvenlik sınırı maxPages).
    func allPrograms(maxPages: Int = 30) async throws -> [Program] {
        var all: [Program] = []
        var page = 1
        while page <= maxPages {
            let json = try await get("hackers/programs", pageQuery(page, 100))
            let items = json["data"].array.map(Program.init(json:))
            all += items
            if !hasNext(json) || items.isEmpty { break }
            page += 1
        }
        return all
    }

    /// `updatedAfter` verilirse yalnızca o tarihten sonra eklenen/güncellenen kapsam öğeleri gelir.
    func structuredScopes(handle: String, updatedAfter: Date? = nil, maxPages: Int = 10) async throws -> [ScopeItem] {
        var all: [ScopeItem] = []
        var page = 1
        while page <= maxPages {
            var q = pageQuery(page, 100)
            if let updatedAfter {
                q.append(URLQueryItem(name: "filter[updated_at__gt]", value: H1Date.isoString(updatedAfter)))
            }
            let json = try await get("hackers/programs/\(handle)/structured_scopes", q)
            let items = json["data"].array.map(ScopeItem.init(json:))
            all += items
            if !hasNext(json) || items.isEmpty { break }
            page += 1
        }
        return all
    }

    func scopeExclusions(handle: String) async throws -> [ScopeExclusion] {
        let json = try await get("hackers/programs/\(handle)/scope_exclusions")
        return json["data"].array.map(ScopeExclusion.init(json:))
    }

    func programUpdates(handle: String) async throws -> [ProgramUpdate] {
        let json = try await get("hackers/programs/\(handle)/updates", pageQuery(1, 25))
        return json["data"].array.map(ProgramUpdate.init(json:))
    }

    // MARK: Ödemeler

    func allPayouts(maxPages: Int = 20) async throws -> [Payout] {
        var all: [Payout] = []
        var page = 1
        while page <= maxPages {
            let json = try await get("hackers/payments/payouts", pageQuery(page, 100))
            let items = json["data"].array.enumerated().map { Payout(json: $0.element, index: all.count + $0.offset) }
            all += items
            if !hasNext(json) || items.isEmpty { break }
            page += 1
        }
        return all
    }
}

/// Kayan pencereli istek sınırlayıcı: son 60 saniyede en fazla `limit` istek.
/// Profil yüklemesi istekleri paralel attığı için kilitli.
final class RateGuard {
    static let shared = RateGuard(limit: 300, window: 60)
    static let scopes = RateGuard(limit: 25, window: 60)

    private let limit: Int
    private let window: TimeInterval
    private var stamps: [Date] = []
    private let lock = NSLock()

    init(limit: Int, window: TimeInterval) {
        self.limit = limit
        self.window = window
    }

    func allow(now: Date = Date()) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        stamps.removeAll { now.timeIntervalSince($0) > window }
        guard stamps.count < limit else { return false }
        stamps.append(now)
        return true
    }
}
