import Foundation

// MARK: - Hacktivity (yayınlanan raporlar)

struct HacktivityItem: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let substate: String?
    let severity: String?
    let url: URL?
    let disclosed: Bool
    let disclosedAt: Date?
    let submittedAt: Date?
    let votes: Int
    let bounty: Double?
    let currency: String?
    let cwe: String?
    let cveIds: [String]
    let reporterUsername: String?
    let reporterName: String?
    let programHandle: String?
    let programName: String?
    let summary: String?

    init(json j: JSONValue) {
        let a = j["attributes"]
        let r = j["relationships"]
        let reporter = r["reporter"]["data"]["attributes"]
        let program = r["program"]["data"]["attributes"]

        id = j["id"].string ?? UUID().uuidString
        title = a["title"].string ?? L("(Başlık gizli)")
        substate = a["substate"].string
        severity = a["severity_rating"].string
        disclosed = a["disclosed"].bool ?? false
        disclosedAt = H1Date.parse(a["disclosed_at"].string)
        submittedAt = H1Date.parse(a["submitted_at"].string)
        votes = a["votes"].int ?? 0
        bounty = a["total_awarded_amount"].double
        currency = program["currency"].string?.uppercased()
        cwe = a["cwe"].string
        cveIds = a["cve_ids"].array.compactMap(\.string)
        reporterUsername = reporter["username"].string
        reporterName = reporter["name"].string
        programHandle = program["handle"].string
        programName = program["name"].string ?? program["handle"].string
        summary = r["report_generated_content"]["data"]["attributes"]["hacktivity_summary"].string
        url = a["url"].string.flatMap(URL.init(string:)) ?? URL(string: "https://hackerone.com/reports/\(id)")
    }
}

// MARK: - Kendi raporlarım

struct MyReport: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let state: String
    let severity: String?
    let programHandle: String?
    let programName: String?
    let weakness: String?
    let createdAt: Date?
    let submittedAt: Date?
    let triagedAt: Date?
    let closedAt: Date?
    let disclosedAt: Date?
    /// Programın ilk yanıtı ve ilk ödül zamanı (istatistikler için; eski önbellekte yoksa nil).
    let firstProgramActivityAt: Date?
    let bountyAwardedAt: Date?
    let bountyTotal: Double
    let cveIds: [String]
    let reporter: JSONValue

    var url: URL? { URL(string: "https://hackerone.com/reports/\(id)") }

    init(json j: JSONValue) {
        let a = j["attributes"]
        let r = j["relationships"]
        let program = r["program"]["data"]["attributes"]

        id = j["id"].string ?? UUID().uuidString
        title = a["title"].string ?? L("(Başlıksız)")
        state = a["state"].string ?? "unknown"
        severity = r["severity"]["data"]["attributes"]["rating"].string
        programHandle = program["handle"].string
        programName = program["name"].string ?? program["handle"].string
        weakness = r["weakness"]["data"]["attributes"]["name"].string
        createdAt = H1Date.parse(a["created_at"].string)
        submittedAt = H1Date.parse(a["submitted_at"].string)
        triagedAt = H1Date.parse(a["triaged_at"].string)
        closedAt = H1Date.parse(a["closed_at"].string)
        disclosedAt = H1Date.parse(a["disclosed_at"].string)
        firstProgramActivityAt = H1Date.parse(a["first_program_activity_at"].string)
        // Ödül zamanı: alan varsa o, yoksa en erken ödül kaydının tarihi.
        bountyAwardedAt = H1Date.parse(a["bounty_awarded_at"].string)
            ?? r["bounties"]["data"].array.compactMap { H1Date.parse($0["attributes"]["created_at"].string) }.min()
        cveIds = a["cve_ids"].array.compactMap(\.string)
        bountyTotal = r["bounties"]["data"].array.reduce(0) { sum, b in
            let ba = b["attributes"]
            return sum + (ba["awarded_amount"].double ?? ba["amount"].double ?? 0)
                       + (ba["awarded_bonus_amount"].double ?? ba["bonus_amount"].double ?? 0)
        }
        reporter = r["reporter"]["data"]["attributes"]
    }
}

// MARK: - Profil (rapordaki reporter ilişkisinden türetilir; API'de ayrı profil endpoint'i yok)

struct ReporterProfile: Hashable, Codable {
    let username: String?
    let name: String?
    let reputation: Double?
    let signal: Double?
    let impact: Double?
    let rank: Int?
    let bio: String?
    let location: String?
    let website: String?
    let createdAt: Date?
    let pictureURL: URL?

    init(json a: JSONValue) {
        username = a["username"].string
        name = a["name"].string
        reputation = a["reputation"].double
        signal = a["signal"].double
        impact = a["impact"].double
        rank = a["rank"].int
        bio = a["bio"].string
        location = a["location"].string
        website = a["website"].string
        createdAt = H1Date.parse(a["created_at"].string)

        let pic = a["profile_picture"]
        if let s = pic.string {
            pictureURL = URL(string: s)
        } else {
            // Bazen {"62x62": "...", "260x260": "..."} şeklinde gelir; en büyüğünü al.
            if case .object(let o) = pic {
                let best = o.sorted { $0.key.count > $1.key.count || ($0.key.count == $1.key.count && $0.key > $1.key) }
                pictureURL = best.first?.value.string.flatMap(URL.init(string:))
            } else {
                pictureURL = nil
            }
        }
    }
}

// MARK: - Kazançlar

struct Earning: Identifiable, Hashable, Codable {
    let id: String
    let amount: Double
    let createdAt: Date?
    let programName: String?
    let kind: String?          // earning-bounty-earned / earning-retest-completed / earning-pentest-completed

    init(json j: JSONValue) {
        let a = j["attributes"]
        // Belgelerde program ilişkisi hem "team" hem "program" adıyla geçiyor; ikisini de dene.
        let rel = j["relationships"]
        let team = rel["team"]["data"]["attributes"].isNull ? rel["program"]["data"]["attributes"] : rel["team"]["data"]["attributes"]
        id = j["id"].string ?? UUID().uuidString
        amount = a["amount"].double ?? 0
        createdAt = H1Date.parse(a["created_at"].string)
        programName = team["name"].string ?? team["handle"].string
        kind = j["type"].string
    }

    var kindLabel: String {
        switch kind {
        case "earning-retest-completed": return L("Retest ücreti")
        case "earning-pentest-completed": return L("Pentest ücreti")
        default: return L("Ödül")
        }
    }
}

struct Page<T> {
    let items: [T]
    let hasNext: Bool
}
