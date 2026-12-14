import Foundation

/// App ile widget arasında paylaşılan profil özeti (App Group üzerinden).
/// Widget API'ye kendisi bağlanmaz; app profili her yüklediğinde bu özeti günceller.
struct WidgetSnapshot: Codable {
    struct RecentReport: Codable, Identifiable {
        var id: String
        var title: String
        var state: String
        var severity: String?
    }

    var username: String
    var name: String?
    var reputation: Double?
    var signal: Double?
    var impact: Double?
    var rank: Int?
    var balance: Double?
    var totalEarnings: Double
    var totalReports: Int
    var resolved: Int
    var open: Int
    var duplicate: Int
    var validRatio: Double?
    var severity: [String: Int]
    var recent: [RecentReport]
    var updatedAt: Date

    /// App Group, bundle kimliğinden türetilir: group.<önek>.H1App (app ve widget için aynı).
    static let appGroup: String = {
        var id = Bundle.main.bundleIdentifier ?? "com.example.H1App"
        if id.hasSuffix(".H1Widget") { id = String(id.dropLast(".H1Widget".count)) }
        return "group." + id
    }()
    private static let key = "profileSnapshot"

    static func load() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: Self.appGroup)?.set(data, forKey: Self.key)
    }

    static func clear() {
        UserDefaults(suiteName: appGroup)?.removeObject(forKey: key)
    }

    static let severityOrder = ["critical", "high", "medium", "low", "none", "unrated"]

    static func compactMoney(_ v: Double?) -> String {
        guard let v else { return "—" }
        return "$" + v.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(AppLanguage.current.locale))
    }

    static let placeholder = WidgetSnapshot(
        username: "hacker", name: "Hacker", reputation: 1250, signal: 5.2, impact: 18.4, rank: nil,
        balance: 500, totalEarnings: 12500, totalReports: 48, resolved: 31, open: 4, duplicate: 7,
        validRatio: 0.78,
        severity: ["critical": 3, "high": 9, "medium": 18, "low": 12, "none": 2, "unrated": 4],
        recent: [
            .init(id: "1", title: "Stored XSS in profile bio", state: "triaged", severity: "high"),
            .init(id: "2", title: "IDOR on /api/v2/orders", state: "resolved", severity: "critical"),
            .init(id: "3", title: "Open redirect in login flow", state: "new", severity: "low"),
        ],
        updatedAt: Date()
    )
}
